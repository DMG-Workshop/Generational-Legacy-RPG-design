## Batch D (roadmap items 125-129): daily and weekly challenges, ghost runs, New Game+, photo mode and an ending for every Age.
## Each starts from a screen, saves only when set (in the saga) and loads clean; a house with none of it plays exactly as before, and
## the autopilot meets none of it.
## Run: godot --headless --path . -s res://tests/test_game_legacy_play.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const LegacyPanel := preload("res://ui/play/legacy_panel.gd")
const PhotoPanel := preload("res://ui/play/photo_panel.gd")
const AgeEndPanel := preload("res://ui/play/age_end_panel.gd")
const ChallengePanel := preload("res://ui/play/challenge_panel.gd")
const NgPlusPanel := preload("res://ui/play/ng_plus_panel.gd")
const PhotoArt := preload("res://ui/play/photo_art.gd")
const Clipboard := preload("res://ui/play/clipboard.gd")
const EndingScreen := preload("res://ui/play/ending_screen.gd")
const LifeScreen := preload("res://ui/play/life_screen.gd")
const HallPanel := preload("res://ui/play/hall_panel.gd")

const RECORDS := "user://test_legacy_records.cfg"
const PHOTOS := "user://test_legacy_photos"

var checks := 0
var fails := 0
var _replay_text := ""


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	GameDynasty.save_path = "user://test_legacy_play.json"
	GameLegacyPlay.records_path = RECORDS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RECORDS))
	ok(GameLegacyPlay.validate().is_empty(), "the data validates: %s" % str(GameLegacyPlay.validate()))
	test_challenge_pure()
	test_challenge_rules()
	test_neutral()
	test_score_and_records()
	test_ghost()
	test_ng_plus()
	await test_photo()
	test_age_endings()
	test_save()
	test_untouched()
	await test_panels()
	await test_screens()
	print("legacy play tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 71) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Wren", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# ---------------------------------------------------------------- 125

func test_challenge_pure() -> void:
	var a := GameLegacyPlay.challenge("daily", 20400)
	ok(a == GameLegacyPlay.challenge("daily", 20400), "a day's challenge is a pure function of the day")
	ok(a["id"] == "daily-20400" and "five_generations" in a["rules"] and (a["rules"] as Array).size() == 3, "a daily is five generations and two more rules: %s" % str(a["rules"]))
	var w := GameLegacyPlay.challenge("weekly", GameLegacyPlay.period_of("weekly", 20400))
	ok("ten_generations" in w["rules"] and (w["rules"] as Array).size() == 4, "a weekly is ten generations and three more")
	var differ := false
	for n in range(20400, 20410):
		if GameLegacyPlay.challenge("daily", n)["seed"] != a["seed"] or GameLegacyPlay.challenge("daily", n)["rules"] != a["rules"]:
			differ = true
	ok(differ, "other days give other challenges")
	ok(GameLegacyPlay.period_of("weekly", 20400) == GameLegacyPlay.period_of("weekly", 20401) or GameLegacyPlay.period_of("weekly", 20401) == GameLegacyPlay.period_of("weekly", 20402), "neighbouring days share a week")
	ok(GameLegacyPlay.challenge("monthly", 1).is_empty(), "an unknown kind is no challenge")


func _challenge(rules: Array) -> Dictionary:
	return {"kind": "daily", "n": 7, "seed": 71, "rules": rules}


func test_challenge_rules() -> void:
	var plain := _house()
	var d := _house()
	GameLegacyPlay.apply_founding(d, {"challenge": _challenge(["five_generations", "gold_halved", "start_cursed", "no_companions", "dear_markets"])})
	ok(d.saga.has("challenge") and d.saga["challenge"]["id"] == "daily-7", "the rules are kept in the saga")
	ok(d.heir.gold == plain.heir.gold / 2, "gold halved halves the founder's purse")
	ok(d.heir.traits.any(func(t): return GameData.trait_def(t).get("category", "") == "curse"), "the founder starts with a curse")
	ok(GameLegacyPlay.mult(d, "hunt_gold_mult") == 0.5 and GameLegacyPlay.mult(d, "work_gold_mult") == 0.5 and GameLegacyPlay.mult(d, "price_mult") == 1.5, "the multipliers are in force")
	ok(is_equal_approx(GameSaga.mult(d, "price_mult"), GameSaga.mult(plain, "price_mult") * 1.5), "and reach the game through GameSaga.mult")
	ok(GameLegacyPlay.hire_block(d) != "" and d.party.hire_block(d, "x") == GameLegacyPlay.text("no_hire"), "no companions shuts the tavern")
	ok(GameHardMode.last_gen(d) == 5, "five generations caps the saga")
	GameAges.jump_to(d, 5)
	d._die("old age")
	ok(d.state == "ended", "the fifth heir's death ends the saga")
	var again := _house()
	GameLegacyPlay.apply_founding(again, {"challenge": _challenge(["five_generations"])})
	again.heir.gold = 10
	GameLegacyPlay.apply_founding(again, {"challenge": _challenge(["gold_halved"])})
	ok(again.heir.gold == 10, "a founding is applied only to a fresh house (here, once)")


func test_neutral() -> void:
	var d := _house()
	ok(GameLegacyPlay.mult(d, "price_mult") == 1.0 and GameLegacyPlay.hire_block(d) == "" and GameLegacyPlay.gen_cap(d) == 0, "without a challenge every hook is neutral")
	ok(GameHardMode.last_gen(d) == GameAges.max_generations(), "and the saga runs its full length")
	d.saga["ghost"] = "GLRP1:AAAA"
	ok(GameLegacyPlay.mult(d, "price_mult") == 1.0, "another key of the saga changes no number")
	GameLegacyPlay.apply_founding(d, {})
	ok(not d.saga.has("challenge"), "an empty founding adds nothing")


func test_score_and_records() -> void:
	var d := _house()
	var s := GameLegacyPlay.score_parts(d)
	ok(int(s["gens"]) == 1 and int(s["score"]) == 100 + d.heir.gold / 50, "the score counts generations and gold: %s" % str(s))
	d.history.append({"gen": 1, "name": "A", "level": 5, "cause": "slain in battle", "gold": 500, "kills": {"grimfang": 1}})
	var s2 := GameLegacyPlay.score_parts(d)
	ok(int(s2["deaths"]) == 1 and int(s2["gold"]) == d.heir.gold + 500, "deaths in battle and gold at death count: %s" % str(s2))
	ok(GameLegacyPlay.best("daily-1") == -1, "no best before one is kept")
	ok(GameLegacyPlay.record("daily-1", 300) and GameLegacyPlay.best("daily-1") == 300, "a first score is a best")
	ok(not GameLegacyPlay.record("daily-1", 200) and GameLegacyPlay.best("daily-1") == 300, "a lower one is not")
	ok(GameLegacyPlay.record("daily-1", 400) and GameLegacyPlay.best("daily-1") == 400, "a higher one is")
	ok(not d.to_dict().has("saga"), "nothing of the records is in the save")


# ---------------------------------------------------------------- 126

func _make_replay() -> String:
	if _replay_text == "":
		var r := GameReplay.begin(9, "Ghost", "mage", "faetouched", "elf")
		r.bot_on(600)
		_replay_text = r.to_text()
	return _replay_text


func test_ghost() -> void:
	var d := _house()
	var t := _make_replay()
	var before := JSON.stringify(d.to_dict())
	var dice: int = d.rng.state
	var res := GameLegacyPlay.set_ghost(d, t)
	ok(res["ok"] and d.saga["ghost"] == t, "a friend's replay is kept: %s" % str(res.get("message", "")))
	var g := GameLegacyPlay.ghost(d)
	ok(g["ok"] and str(g["house"]) != "" and not (g["rows"] as Array).is_empty(), "it plays back into a history")
	var rows := GameLegacyPlay.compare(d)
	ok(rows.size() >= (g["rows"] as Array).size() and int(rows[0]["gen"]) == 1 and not (rows[0]["mine"] as Dictionary).is_empty() and not (rows[0]["theirs"] as Dictionary).is_empty(), "compared generation by generation")
	ok(GameLegacyPlay.side_line(rows[0]["theirs"]).contains("level"), "each side says the heir's deeds")
	ok(d.rng.state == dice, "the ghost draws none of this house's dice")
	var after := d.to_dict().duplicate(true)
	after["saga"].erase("ghost")
	if (after["saga"] as Dictionary).is_empty():
		after.erase("saga")
	ok(JSON.stringify(after) == before, "and changes nothing but the kept text")
	ok(not GameLegacyPlay.set_ghost(d, "hello")["ok"], "something that is no replay is refused")
	var big := "GLRP1:" + "A".repeat(int(GameLegacyPlay.data()["ghost"]["max_chars"]) + 4)
	ok(not GameLegacyPlay.set_ghost(d, big)["ok"] and d.saga["ghost"] == t, "a replay over the cap is refused")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.saga.get("ghost") == t and GameLegacyPlay.compare(back).size() == rows.size(), "it loads back and the comparison is recomputed")
	GameLegacyPlay.clear_ghost(d)
	ok(not d.saga.has("ghost") and GameLegacyPlay.compare(d).is_empty(), "and can be sent away")


# ---------------------------------------------------------------- 127

func test_ng_plus() -> void:
	var old := _house(81)
	old.heirlooms.append({"name": "Dragonfang", "boss": "Ancient Dragon", "gen": 3})
	old.state = "ended"
	var choices := GameLegacyPlay.ng_choices(old)
	ok(choices.any(func(c): return c["kind"] == "relic" and c["id"] == "Dragonfang"), "the old house's heirloom can be kept")
	ok(choices.any(func(c): return c["kind"] == "trait" and c["id"] == "faetouched"), "and the last heir's bloodline trait")
	var relic: Dictionary = choices.filter(func(c): return c["kind"] == "relic")[0]
	var nd := GameLegacyPlay.new_game_plus(old, relic)
	ok(nd.heirlooms.any(func(h): return h["name"] == "Dragonfang") and nd.heir.heirloom_bonus > 0.0, "the relic hangs in the new hall and gives its bonus")
	ok(nd.saga.get("ng_plus", {}).get("house") == old.dynasty_name and nd.saga["ng_plus"]["kind"] == "relic", "the new house remembers the old one")
	ok(nd.heir.class_id == old.heir.class_id and nd.heir.race_id == old.heir.race_id, "the founder is of the last heir's class and race")
	ok(GameLegacyPlay.new_game_plus(old, relic).seed_value == nd.seed_value, "the new seed is keyed on the old house")
	var trait_c: Dictionary = choices.filter(func(c): return c["kind"] == "trait")[0]
	var nt := GameLegacyPlay.new_game_plus(old, trait_c)
	ok("faetouched" in nt.heir.traits and nt.saga["ng_plus"]["kind"] == "trait", "a kept trait is the founder's")
	ok(nt.heirlooms.is_empty(), "and no relic comes with it")


# ---------------------------------------------------------------- 128

func test_photo() -> void:
	var d := _house()
	d.heir.gold = 5000
	d.heir.age = d.heir.family_min_age() + 1.0
	if d.can_found_family():
		d.found_family(0)
	var before := JSON.stringify(d.to_dict())
	var cast := GameLegacyPlay.photo_cast(d)
	ok(cast[0] == d.heir, "the heir poses first")
	var img := PhotoArt.compose(d, "meadow", "House Test")
	var size: Array = GameLegacyPlay.data()["photo"]["size"]
	ok(img != null and img.get_width() == int(size[0]) and img.get_height() == int(size[1]), "the picture is made at its size")
	ok(img.get_pixel(1, 1) != PhotoArt.compose(d, "dusk", "House Test").get_pixel(1, 1), "the backdrop changes the picture")
	var path := PhotoArt.save(d, img, PHOTOS)
	ok(path != "" and FileAccess.file_exists(path), "it is saved as a PNG: %s" % path)
	var back := Image.load_from_file(ProjectSettings.globalize_path(path)) if path != "" else null
	ok(back != null and back.get_width() == img.get_width(), "and reads back")
	ok(JSON.stringify(d.to_dict()) == before, "nothing in the dynasty changes")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ---------------------------------------------------------------- 129

func _aged_house() -> GameDynasty:
	var d := _house()
	d.history.append({"gen": 2, "name": "Brin", "level": 31, "cause": "slain in battle", "gold": 2500, "kills": {"grimfang": 2}, "class_id": "warrior", "race_id": "human"})
	d.history.append({"gen": 3, "name": "Cass", "level": 12, "cause": "slain in battle", "gold": 3000, "kills": {}, "class_id": "warrior", "race_id": "human"})
	GameAges.jump_to(d, GameAges.age_length() + 1)
	return d


func test_age_endings() -> void:
	var fresh := _house()
	ok(GameLegacyPlay.pending_age(fresh) == 0 and GameLegacyPlay.age_endings(fresh).is_empty(), "a house in its first Age has no ending")
	var d := _aged_house()
	ok(GameLegacyPlay.pending_age(d) == 1, "a house in Age 2 has Age 1's ending waiting")
	var e := GameLegacyPlay.age_ending(d, 1)
	var lines: Array = e["lines"]
	ok(str(lines[0]).contains("Age 1") and lines.any(func(l): return str(l).contains("heirs died with a blade")), "the lines follow how the house stood: %s" % str(lines))
	ok(lines.any(func(l): return str(l).contains("gold on average")), "a rich Age says so")
	ok(lines.size() <= int(GameLegacyPlay.data()["age_endings"]["max_lines"]) + 1, "at most the data's lines")
	ok(GameLegacyPlay.age_ending(d, 2).is_empty(), "the Age under way has no ending yet")
	ok(not d.saga.has("age_seen"), "nothing is kept until the player has seen one")
	GameLegacyPlay.mark_seen(d, 1)
	ok(d.saga["age_seen"] == 1 and GameLegacyPlay.pending_age(d) == 0, "seen once, it does not open again")
	ok(GameLegacyPlay.age_endings(d).size() == 1, "and it is listed afterwards")


func test_save() -> void:
	var d := _house()
	GameLegacyPlay.apply_founding(d, {"challenge": _challenge(["five_generations", "lean_hunts"])})
	d.saga["ng_plus"] = {"house": "Old", "kind": "relic", "id": "Fang", "name": "Fang"}
	d.saga["age_seen"] = 2
	d.saga["ghost"] = "GLRP1:abcd"
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	for k in ["challenge", "ng_plus", "age_seen", "ghost"]:
		ok(back.saga.get(k) == d.saga[k], "%s is kept" % k)
	ok(GameLegacyPlay.gen_cap(back) == 5, "the challenge's rules are in force after a load")
	var bad := d.to_dict()
	bad["saga"] = {"challenge": {"kind": "daily", "n": "x", "rules": []}, "ng_plus": {"house": 3}, "age_seen": "two", "ghost": 5}
	ok(GameDynasty.from_dict(bad).saga.is_empty(), "damaged entries are dropped")
	var odd := d.to_dict()
	odd["saga"] = {"challenge": {"kind": "weekly", "n": 3, "seed": 4, "rules": ["nope", "lean_hunts", 7]}}
	ok(GameDynasty.from_dict(odd).saga["challenge"]["rules"] == ["lean_hunts"], "unknown rules are dropped from a challenge")
	var old := _house().to_dict()
	old.erase("saga")
	ok(GameDynasty.from_dict(old).saga.is_empty(), "an old save without any of it loads")


func test_untouched() -> void:
	var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var bot := GameBot.new()
	var guard := 0
	while d.gen < 3 and guard < 3000:
		guard += 1
		bot.step(d)
	ok(d.saga.is_empty(), "the autopilot meets none of it")


# ---------------------------------------------------------------- the screens

func test_panels() -> void:
	var host := Control.new()
	root.add_child(host)
	Clipboard.fake = true
	var d := _aged_house()
	var changed := [0]
	var p: Control = LegacyPanel.new()
	p.dynasty = d
	p.on_change = func(): changed[0] += 1
	host.add_child(p)
	await _frames(2)
	ok(p.find_child("LegacyScroll", true, false) is ScrollContainer and p.find_child("GhostImport", true, false) != null and p.find_child("Photo", true, false) != null, "the Legacy panel draws")
	Clipboard.fake_text = _make_replay()
	(p.find_child("GhostImport", true, false) as Button).pressed.emit()
	await _frames(2)
	ok(d.saga.has("ghost") and changed[0] == 1 and p.find_child("GhostRows", true, false) != null, "a pasted replay becomes the ghost and is compared")
	(p.find_child("Photo", true, false) as Button).pressed.emit()
	await _frames(2)
	var photo: Control = p.find_children("*", "", true, false).filter(func(n): return n.get_script() == PhotoPanel).front()
	ok(photo != null and photo.image != null, "the Photo button opens photo mode")
	photo.folder = PHOTOS
	(photo.find_child("Backdrop_winter", true, false) as Button).pressed.emit()
	(photo.find_child("SavePhoto", true, false) as Button).pressed.emit()
	await _frames(1)
	ok(photo.backdrop == "winter" and photo.last_path != "" and FileAccess.file_exists(photo.last_path), "a backdrop is chosen and the picture saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(photo.last_path))
	p.queue_free()
	# the Age's ending scene marks it seen
	var a: Control = AgeEndPanel.new()
	a.dynasty = d
	a.age = 1
	host.add_child(a)
	await _frames(2)
	ok(d.saga.get("age_seen") == 1, "showing an Age's ending marks it seen")
	a.queue_free()
	# the challenge panel
	var got := [{}]
	var c: Control = ChallengePanel.new()
	c.day = 20400
	c.on_begin = func(ch): got[0] = ch
	host.add_child(c)
	await _frames(2)
	(c.find_child("Begin_weekly", true, false) as Button).pressed.emit()
	ok(got[0] == GameLegacyPlay.challenge("weekly", GameLegacyPlay.period_of("weekly", 20400)), "Begin hands the week's challenge on")
	# the New Game+ panel
	var old := _house(81)
	old.heirlooms.append({"name": "Dragonfang", "boss": "Ancient Dragon", "gen": 3})
	var f := [{}]
	var n: Control = NgPlusPanel.new()
	n.dynasty = old
	n.on_choose = func(x): f[0] = x
	host.add_child(n)
	await _frames(2)
	(n.find_child("Keep0", true, false) as Button).pressed.emit()
	ok(f[0].get("legacy", {}).get("ng_plus", {}).get("id") == "Dragonfang", "a choice hands its founding on")
	# the Family Hall's Photo button
	var h: Control = HallPanel.new()
	h.dynasty = _house()
	host.add_child(h)
	await _frames(2)
	ok(h.find_child("Photo", true, false) != null, "the Family Hall has a Photo button")
	host.queue_free()
	await _frames(2)


func _btn(n: Node, t: String) -> Button:
	for c in n.find_children("*", "Button", true, false):
		if (c as Button).text == t or c.name == t:
			return c
	return null


func test_screens() -> void:
	root.size = Vector2i(1280, 720)
	var app := GameApp.new()
	app.death_panel_on = false
	root.add_child(app)
	await _frames(3)
	app.use_slot(1)
	# the title's challenge: founded with the seed and rules
	var title = app.current
	title._show_page("new")
	await _frames(2)
	ok(_btn(title, "Challenges") != null, "the founding form has a Challenges button")
	var cp: Control = title._open_challenges()
	cp.day = 20400
	GameSaves.delete(1)
	title._begin_challenge(GameLegacyPlay.challenge("daily", 20400))
	await _frames(3)
	var d: GameDynasty = app.dynasty
	var want := GameLegacyPlay.challenge("daily", 20400)
	ok(d != null and d.seed_value == int(want["seed"]) and d.saga["challenge"]["rules"] == want["rules"], "the house is founded with the challenge's seed and rules")
	d.pending_event = {}
	app.show_state()   # the open world may come first (the menu's Start in)
	await _frames(3)
	ok(app.current is LifeScreen and _btn(app.current, GameLegacyPlay.text("legacy_button")) != null and _btn(app.current, GameLegacyPlay.text("photo_button")) != null, "the life screen has the Legacy and Photo buttons")
	# an Age passed opens its ending once
	d.history.append({"gen": 2, "name": "Brin", "level": 31, "cause": "slain in battle", "gold": 2500, "kills": {}, "class_id": "warrior", "race_id": "human"})
	d.saga.erase("challenge")   # the five-generation cap would end the saga at the jump
	GameAges.jump_to(d, GameAges.age_length() + 1)
	d.pending_event = {}
	app.show_state()
	await _frames(3)
	ok(app.current.get_children().any(func(c): return c.get_script() == AgeEndPanel), "the life screen opens the Age's ending")
	ok(d.saga.get("age_seen") == 1, "and it is marked seen")
	app.show_state()
	await _frames(3)
	ok(not app.current.get_children().any(func(c): return c.get_script() == AgeEndPanel), "it does not open twice")
	# the ending: a challenge's score and New Game+
	d.saga["challenge"] = GameLegacyPlay._clean_challenge(want)
	d._die("old age")
	ok(d.state == "ended", "the capped saga ends")
	app.show_state()
	await _frames(3)
	var es: Control = app.current
	ok(es is EndingScreen and es.find_child("ChallengeScore", true, false) != null and GameLegacyPlay.best(str(want["id"])) >= 0, "the ending shows the score and keeps a best")
	d.heirlooms.append({"name": "Dragonfang", "boss": "Ancient Dragon", "gen": 3})
	var old_name := d.dynasty_name
	var ng: Control = es.open_ng_plus()
	await _frames(2)
	(ng.find_child("Keep0", true, false) as Button).pressed.emit()
	await _frames(3)
	ok(app.dynasty != d and app.dynasty.saga.get("ng_plus", {}).get("house") == old_name and app.dynasty.heirlooms.any(func(x): return x["name"] == "Dragonfang"), "New Game+ founds a house keeping the relic")
	ok(app.current is LifeScreen, "and plays on in it")
	app.queue_free()
	await _frames(2)
	GameSaves.delete(1)
