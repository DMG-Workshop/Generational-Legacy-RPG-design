## The heir's family at home in the open world (GameFamilyHome): who they are is what the state says and changes with it at once (a wedding, a
## birth, a death, a succession, a match, a wanderer's return, a governor sent away, a house with nobody), how children grow, their day (in bed,
## at table, out on ground that can be stood on), that it costs nothing away from the house and draws no dice, what they say and what may be done
## with them, that they run indoors in an alarm, the heir's homecoming and its save, and both views of the open world.
## Run: godot --headless --path . -s res://tests/test_game_family_home.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const FamilyArt := preload("res://ui/play/family_art.gd")
const TalkPanel := preload("res://ui/play/talk_panel.gd")
const DIR := "user://test_family_home/"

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	GameDynasty.save_path = DIR + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.set_access("reduced_motion", true)
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	for t in ["test_data", "test_nobody", "test_who", "test_growing", "test_leaving", "test_kin", "test_succession", "test_day", "test_rooms", "test_costs", "test_events", "test_talk", "test_actions", "test_alarm", "test_homecoming", "test_save", "test_inside"]:
		call(t)
	for view in ["top", "25d"]:
		await test_screen(view)
	UiSettings.force_touch = -1
	print("family home tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _hour(d: GameDynasty, hour: float) -> void:
	d.world_seconds += float(GameDay.setting("day_seconds")) * fposmod(hour - GameDay.hour(d), 24.0) / 24.0


func _fresh(seed_value: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world.weather_id = "clear"
	d.heir.age = 45.0
	d.heir.gold = 5000
	return d


func _child(d: GameDynasty, name: String, age: int, sex: String = GameSex.FEMALE) -> GameHeir:
	var c := GameHeir.new()
	c.id = 5000 + d.heir.children.size()
	c.name = name
	c.surname = d.dynasty_name
	c.sex = sex
	c.race_id = "human"
	c.class_id = "ranger"
	c.parent_names = [d.heir.name, ""]
	d.heir.children.append(c)
	GameFamilyDrama.note_children(d)
	_age(d, c, age)
	return c


func _age(d: GameDynasty, c: GameHeir, age: int) -> void:
	GameFamilyDrama._row(d, "kids", "id", c.id)["born"] = floori(d.world.year) - age


## A house with a spouse and children of 16, 11, 5 and 1.
func _family(seed_value: int = 77) -> GameDynasty:
	var d := _fresh(seed_value)
	d.found_family()
	GameFamilyDrama.begin(d)
	d.heir.children = []
	d.bloodline["drama"].erase("kids")
	for r in [["Mira", 16, GameSex.FEMALE], ["Corin", 11, GameSex.MALE], ["Wynn", 5, GameSex.FEMALE], ["Odo", 1, GameSex.MALE]]:
		_child(d, r[0], r[1], r[2])
	return d


func _warm(d: GameDynasty) -> void:
	for i in 5000:
		if GameFamilyHome.warm(d):
			return
	ok(false, "the household's ways are all known in the end")


func _names(d: GameDynasty) -> Array:
	return GameFamilyHome.people(d).map(func(p): return p["name"])


func _of(d: GameDynasty, name: String) -> Dictionary:
	for p in GameFamilyHome.people(d):
		if p["name"] == name:
			return p
	return {}


func _who(d: GameDynasty, name: String, asleep: bool = false) -> Dictionary:
	var p := _of(d, name)
	return {"id": p["id"], "job_id": "kin", "job": p["job"]["name"], "work": "", "race": p["race"], "class": p["class"], "scale": p["scale"], "creature": "", "place": "hearthmere", "gate": "", "asleep": asleep}


func _finds(change: Callable, what: String) -> void:
	var keep: Dictionary = GameFamilyHome.data().duplicate(true)
	change.call(GameFamilyHome.data())
	ok(not GameFamilyHome.validate().is_empty(), "the check finds %s" % what)
	GameFamilyHome._cache = keep


# ---------------------------------------------------------------- the data

func test_data() -> void:
	ok(GameFamilyHome.validate().is_empty(), "the data is sound: %s" % str(GameFamilyHome.validate()))
	_finds(func(x): x.erase("days"), "a missing part")
	_finds(func(x): x["settings"]["kin_most"] = "three", "a setting that is no number")
	_finds(func(x): x["color"] = "gold", "a colour that is none")
	_finds(func(x): x["stages"][1]["until"] = 0.05, "stages out of order")
	_finds(func(x): x["days"]["child"][0] = ["moon", "about"], "an unknown place")
	_finds(func(x): x["meals"][1] = [10, 11], "a meal while they are out")
	_finds(func(x): x["bed"]["young"][0] = 15, "a bedtime before they are home")
	_finds(func(x): x["plan"]["beds"][0] = [8, 1], "a bed through the wall")
	_finds(func(x): x["plain_class"] = "peasant", "a class there is not")
	var lines := GameFamilyHome.lines()
	var kept: String = lines["greet.babe.1"]
	lines["greet.babe.1"] = "{nonsense}"
	ok(not GameFamilyHome.validate().is_empty(), "the check finds a placeholder nobody fills")
	lines["greet.babe.1"] = kept
	lines["greet.uncle.1"] = "Hello."
	ok(not GameFamilyHome.validate().is_empty(), "the check finds a line nobody says")
	lines.erase("greet.uncle.1")
	ok(GameFamilyHome.validate().is_empty(), "and is content again")


# ---------------------------------------------------------------- who they are

func test_nobody() -> void:
	var d := _fresh()
	_hour(d, 11.0)
	ok(GameFamilyHome.people(d).is_empty() and GameFamilyHome.home(d, 11.0).is_empty(), "a heir with no family has nobody at home")
	var b := GameFamilyHome.house()
	ok(not b.is_empty() and is_same(GameFamilyHome.lived_in(d, b), b), "the family house stands, empty")
	ok(GameFamilyHome.walkers_near(d, float(b["door"].x), float(b["door"].y), 40.0, 11.0).is_empty() and GameFamilyHome.indoors(d).is_empty(), "nobody is about it")
	ok(not GameTalk.nearby(d, float(b["door"].x), float(b["door"].y), 11.0, 40.0, 40.0).any(func(w): return GameFamilyHome.is_kin(w)), "nobody to talk to")
	d.found_family()
	ok(d.heir.spouse.name in _names(d) and _names(d).size() == 1 + d.heir.children.size(), "a wedding, and the family is there at once")


func test_who() -> void:
	var d := _family()
	ok(_names(d) == [d.heir.spouse.name, "Mira", "Corin", "Wynn", "Odo"], "the spouse and the children are at home: %s" % str(_names(d)))
	ok(_of(d, "Mira")["job"]["name"] == "Mira, your daughter" and _of(d, "Corin")["word"] == "your son", "each is named for what they are to the heir")
	ok(_of(d, "Mira")["stage"] == "youth" and _of(d, "Corin")["stage"] == "child" and _of(d, "Wynn")["stage"] == "small" and _of(d, "Odo")["stage"] == "babe", "each is of their stage")
	ok(is_same(_of(d, "Mira")["look"], d.heir.children[0]), "a youth is drawn as the family draws them")
	var plain: GameHeir = _of(d, "Wynn")["look"]
	ok(plain.class_id == "monk" and plain.id == d.heir.children[2].id and plain.name == "Wynn" and d.heir.children[2].class_id == "ranger", "a small child carries no arms, but keeps their face and shirt")
	ok(is_same(GameFamilyHome.people(d), GameFamilyHome.people(d)), "the list is kept")
	_child(d, "Pip", 0)
	ok("Pip" in _names(d), "a birth, and the babe is there at once")
	d.heir.children.back().parent_names = ["(fostered by Tess)"]
	d.heir.children.back().sex = GameSex.MALE
	GameFamilyHome._sig = 0
	ok(_of(d, "Pip")["word"] == "your foster son", "a foundling is a foster child")
	var e := _family(78)
	ok(not GameFamilyHome.people(e).any(func(p): return p["name"] == "Pip"), "another house has its own family")
	e.bloodline["drama"].erase("kids")
	ok(_of(e, "Mira")["age"] == -1 and _of(e, "Mira")["stage"] == "child", "a child whose birth is not known is a child, and no age is said")


func test_growing() -> void:
	var d := _family()
	var c: GameHeir = d.heir.children[0]
	var last := 0.0
	var stages: Array = []
	for age in range(0, 20):
		_age(d, c, age)
		GameFamilyHome._sig = 0
		var p := _of(d, "Mira")
		ok(float(p["scale"]) >= last, "taller at %d" % age) if float(p["scale"]) < last else null
		last = float(p["scale"])
		if stages.is_empty() or stages.back() != p["stage"]:
			stages.append(p["stage"])
	ok(stages == ["babe", "small", "child", "youth", "grown"], "a child grows through every stage: %s" % str(stages))
	ok(is_equal_approx(last, GameVillagers.scale_of("human")), "to a grown one's size")
	_age(d, c, 5)
	GameFamilyHome.people(d)
	d.world.year += 1.0
	ok(_of(d, "Mira")["age"] == 6, "a year passes and they are a year older")


func test_leaving() -> void:
	var d := _family()
	var c: GameHeir = d.heir.children[0]
	GameFamilyDrama._leave(d, c, "wed", "House Vane")
	GameFamilyDrama._kin(d, c, "helper")
	ok("Mira" not in _names(d), "a wedded child lives in the other house, helper or not")
	ok(GameFamilyHome.events(d).any(func(e): return e["key"] == "wed" and e["vals"]["house"] == "House Vane"), "and is spoken of")
	var w: GameHeir = d.heir.children[1]
	GameFamilyDrama._leave(d, w, "left")
	GameFamilyDrama._kin(d, w, "wanderer")
	ok("Corin" not in _names(d), "one who walked out is gone")
	d.bloodline["kin"].back()["role"] = "returned"
	ok(_names(d).count("Corin") == 1 and _of(d, "Corin")["word"] == "your son", "and is there again when they come home")
	d.kingdom["crown"] = {"governors": [{"town": "ironford", "id": d.heir.children[2].id, "name": "Wynn " + d.dynasty_name, "gen": 0}]}
	ok("Wynn" not in _names(d), "one who governs a town lives there")
	d.kingdom.erase("crown")
	ok("Wynn" in _names(d), "and comes home from it")


func test_kin() -> void:
	var d := _family()
	d.gen = 3
	var row := func(name: String, gen: int, role: String) -> Dictionary: return {"name": name + " " + d.dynasty_name, "race_id": "human", "class_id": "rogue", "gen": gen, "role": role}
	d.bloodline["kin"] = [row.call("Una", 3, "helper"), row.call("Bram", 3, "twin"), row.call("Lost", 3, "wanderer"), row.call("Old", 2, "helper"), row.call("Gone", 1, "twin")]
	ok(_of(d, "Una")["word"] == "of your own blood" and _of(d, "Bram")["word"] == "your twin", "a brother or sister who stands by the house, and a twin")
	ok(_of(d, "Lost").is_empty() and _of(d, "Old").is_empty() and _of(d, "Gone").is_empty(), "not a wanderer, nor one who may have wed away, nor the long dead")
	d.bloodline["kin"] = range(6).map(func(i): return row.call("Kin%d" % i, 3, "helper"))
	ok(GameFamilyHome.people(d).size() == 5 + int(GameFamilyHome.setting("kin_most")), "the house does not fill with kin")
	d.bloodline["kin"] = []
	d.saga["advisor"] = {"name": "Hester Ashdown", "level": 9, "years": 3, "class_id": "mage", "race_id": "human"}
	ok(_of(d, "Hester")["stage"] == "elder" and _of(d, "Hester")["word"] == "who led the house before you", "an old heir who stepped down is there")
	d.heir.parent_names = ["Hester", "Joss"]
	GameFamilyHome._sig = 0
	ok(_of(d, "Hester")["word"] == "your parent", "and is known for the heir's parent")
	d.saga.erase("advisor")
	ok(_of(d, "Hester").is_empty(), "until they die")


func test_succession() -> void:
	var d := _family()
	_hour(d, 10.0)
	_warm(d)
	var spouse := d.heir.spouse.name
	var kids := d.heir.children.map(func(c): return c.name)
	d._die("a fall")
	ok(d.state == "succession" and GameFamilyHome.people(d).is_empty(), "between two heirs nobody is shown")
	d.choose_heir(0)
	ok(d.state == "life" and spouse not in _names(d), "the new heir's house is their own")
	ok(d.heir.name in kids and d.heir.name not in _names(d), "the heir is not their own kin")
	ok(GameFamilyHome.home(d, 10.0).is_empty() == GameFamilyHome.people(d).is_empty(), "the house holds whoever there is")
	d.bloodline["kin"] = [{"name": "Corin " + d.dynasty_name, "race_id": "human", "class_id": "ranger", "gen": d.gen, "role": "helper"}]
	ok(_of(d, "Corin")["stage"] == "sibling", "a brother who stands by the new heir is there")
	if int(d.heir.life.get("grief", 0)) > 0:
		ok(GameFamilyHome.events(d)[0]["key"] == "death" and GameFamilyHome.events(d)[0]["vals"]["dead"] == "Tess", "the dead are spoken of first, by their name")


# ---------------------------------------------------------------- the day

func test_day() -> void:
	for seed_value in [77, 5]:
		var d := _family(seed_value)
		d.bloodline["kin"] = [{"name": "Bram X", "race_id": "human", "class_id": "rogue", "gen": d.gen, "role": "twin"}]
		var dice: int = d.rng.state
		_warm(d)
		var b := GameFamilyHome.house()
		var been := {}
		var bad_ground := 0
		var twice := 0
		var both := 0
		for q in 24 * 6:
			var hour := q / 6.0
			_hour(d, hour)
			hour = GameDay.hour(d)
			var o := GameFamilyHome.home(d, hour)
			var out := GameFamilyHome.walkers_near(d, float(b["door"].x), float(b["door"].y), 60.0, hour)
			var cells := {}
			for i in (o["people"] as Array).size():
				var p: Dictionary = o["people"][i]
				var inside := GameVillagers.present(d, o, i, hour)
				var seen := out.filter(func(w): return w["id"] == p["id"])
				both += 0 if inside != (seen.size() == 1) else 1
				if inside:
					var c: Vector2i = GameVillagers.spot(o, i, hour, false)["cell"]
					twice += 1 if cells.has(c) else 0
					cells[c] = true
				else:
					been[p["stage"]] = true
					var t := Vector2i(floori(float(seen[0]["x"])), floori(float(seen[0]["z"])))
					bad_ground += 0 if GameBehaviour.ground_walkable(d, t.x, t.y, false, true) or t == b["door"] else 1
					ok(Vector2(t).distance_to(Vector2(b["door"])) < 60.0, "%s keeps near home" % p["name"]) if Vector2(t).distance_to(Vector2(b["door"])) >= 60.0 else null
			if hour < 7.0 or hour > 19.0 or GameFamilyHome.meal(hour):
				ok(out.is_empty(), "nobody is out at %.1f" % hour) if not out.is_empty() else null
		ok(both == 0, "seed %d: everybody is at home or out of doors, never both or neither (%d)" % [seed_value, both])
		ok(twice == 0, "seed %d: no two share a place in the house (%d)" % [seed_value, twice])
		ok(bad_ground == 0, "seed %d: they walk where one can walk (%d)" % [seed_value, bad_ground])
		ok(not been.has("babe") and been.has("small") and been.has("child") and been.has("spouse"), "seed %d: all but the babe are out in the day: %s" % [seed_value, str(been.keys())])
		ok(d.rng.state == dice, "no die of the game's is drawn")
		var first := GameFamilyHome.walkers_near(d, float(b["door"].x), float(b["door"].y), 60.0, 10.0).map(func(w): return [w["id"], w["x"], w["z"]])
		GameFamilyHome._trips.clear()
		GameFamilyHome._sig = 0
		_warm(d)
		ok(first == GameFamilyHome.walkers_near(d, float(b["door"].x), float(b["door"].y), 60.0, 10.0).map(func(w): return [w["id"], w["x"], w["z"]]), "worked out again, the day is the same")


func test_rooms() -> void:
	var d := _family()
	_warm(d)
	var space := GameGoal.house_space()
	for row in [[23.0, "bedroom", true], [12.5, "kitchen", false]]:
		_hour(d, row[0])
		var all := GameFamilyHome.indoors(d)
		var cells := {}
		for p in all:
			cells[p["cell"]] = true
			ok(GameSpaces.room_at(space, p["cell"].x, p["cell"].y) == row[1] and p["asleep"] == row[2], "%s is in the %s at %.1f" % [p["name"], row[1], row[0]])
		ok(all.size() == 5 and cells.size() == 5, "all five are in at %.1f, each in a place of their own" % row[0])
	_hour(d, 20.5)
	ok(GameFamilyHome.indoors(d).filter(func(p): return p["asleep"]).size() == 2, "the small ones are abed first")
	for use in ["beds", "table", "floor"]:
		ok(GameInterior.entry() not in GameFamilyHome.room_cells(use), "nobody stands in the way in (%s)" % use)


func test_costs() -> void:
	var d := _family()
	GameFamilyHome._trips.clear()
	GameFamilyHome._sig = 0
	var n := GameFamilyHome.searches
	var door: Vector2i = GameFamilyHome.house()["door"]
	for i in 50:
		GameFamilyHome.walkers_near(d, float(door.x) + 200.0, float(door.y), 40.0, 10.0)
	ok(GameFamilyHome.searches == n and GameFamilyHome._trips.is_empty(), "nothing is worked out far from the house")
	GameFamilyHome.walkers_near(d, float(door.x), float(door.y), 40.0, 10.0)
	ok(GameFamilyHome._trips.size() <= 1 and GameFamilyHome.searches - n == 1, "one way at a time near it")
	_warm(d)
	var trips := GameFamilyHome._trips.duplicate(true)
	var cells: Variant = GameFamilyHome.data()["settings"]["cells"]
	GameFamilyHome.data()["settings"]["cells"] = 100000
	GameFamilyHome._trips.clear()
	GameFamilyHome._sig = 0
	_warm(d)
	GameFamilyHome.data()["settings"]["cells"] = cells
	ok(trips == GameFamilyHome._trips, "and a way found a little at a time is the way found at once")
	n = GameFamilyHome.searches
	for i in 50:
		GameFamilyHome.walkers_near(d, float(door.x), float(door.y), 40.0, 8.0 + i * 0.2)
	ok(GameFamilyHome.searches == n, "and what is known is kept")


# ---------------------------------------------------------------- what they say and do

func _events(d: GameDynasty) -> Array:
	return GameFamilyHome.events(d).map(func(e): return e["key"])


func test_events() -> void:
	var d := _family()
	d.heir.full_heal()
	ok(_events(d).is_empty(), "nothing has happened, and nothing is made up: %s" % str(_events(d)))
	d.heir.hp = 1
	ok(_events(d) == ["hurt"], "a wounded heir is seen to be hurt")
	d.heir.life["injuries"] = ["bad_knee"]
	ok(_events(d) == ["wound"] and GameFamilyHome.events(d)[0]["vals"]["wound"] == "that knee of yours", "a lasting wound is named")
	d.heir.life["injuries"] = []
	d.heir.full_heal()
	_child(d, "Pip", 0)
	ok(_events(d) == ["birth"], "a babe is news")
	d.world.year += 1.0
	ok(_events(d).is_empty(), "for a year")
	d.heir.children[0].diseases = [{"id": "camp_cough", "years": 0.0}]
	ok(_events(d) == ["sick"], "a sickness is spoken of")
	d.heir.children[0].diseases = []
	GameFamilyDrama.name_heir(d, d.heir.children[0])
	ok(_events(d) == ["named"], "and who is named heir")
	var said := GameFamilyHome.reply(d, _who(d, "Mira"), "kin_home", 10.0)
	ok("ou named me heir" in said["text"] or "have the house after you" in said["text"], "who says so themselves: %s" % said["text"])


func test_talk() -> void:
	var d := _family()
	d.gen = 2
	d.bloodline["kin"] = [{"name": "Bram X", "race_id": "human", "class_id": "rogue", "gen": 2, "role": "twin"}, {"name": "Una X", "race_id": "human", "class_id": "rogue", "gen": 1, "role": "returned"}]
	d.saga["advisor"] = {"name": "Hester X", "level": 9, "years": 3, "class_id": "mage", "race_id": "human"}
	d.heir.children[0].traits = ["mageblood"]
	d.last_death = {"name": "Old Tom", "cause": "old age"}
	var dice: int = d.rng.state
	var bad: Array = []
	for set_up in ["quiet", "news", "alone"]:
		if set_up == "news":
			d.heir.life["grief"] = 1
			d.heir.life["injuries"] = ["lost_eye"]
			_child(d, "Pip", 0)
			d.bloodline["drama"]["matches"] = [{"id": d.heir.children[0].id, "kind": "rival", "house": GameRivals.ids()[0], "terms": "peace", "gold": 0, "heart": "resent", "year": 9}]
		elif set_up == "alone":
			d.heir.children = []
			d.heir.life = {}
		for day in 6:
			d.world_seconds += float(GameDay.setting("day_seconds"))
			_hour(d, 9.0 + day)
			for p in GameFamilyHome.people(d):
				for asleep in [false, true]:
					var who := _who(d, p["name"], asleep)
					var t := GameTalk.talk(d, who, GameDay.hour(d))
					var all: Array = [t["text"], GameFamilyHome.call_line(d, who, day)]
					for c in ["kin_home", "kin_self"]:
						var r := GameTalk.reply(d, who, c, GameDay.hour(d))
						ok(r["ok"] == (not asleep and p["stage"] != "babe"), "%s answers when they can" % p["name"]) if r["ok"] != (not asleep and p["stage"] != "babe") else null
						all.append(r["text"])
					for l in all:
						if "{" in l or "greet." in l or "  " in l or "%" in l:
							bad.append(l)
					ok(t["ok"] and str(t["bare"]) != "" and str(t["text"]).begins_with(p["name"]), "%s says something" % p["name"]) if str(t["bare"]) == "" else null
	ok(d.rng.state == dice, "and none of it draws a die")
	ok(bad.is_empty(), "every line is whole: %s" % str(bad.slice(0, 4)))
	d = _family()
	d.heir.full_heal()
	_age(d, d.heir.children[0], 17)
	GameFamilyHome._sig = 0
	ok("17" in GameFamilyHome.reply(d, _who(d, "Mira"), "kin_self", 10.0)["text"], "one who is nearly grown says so, and how old")
	var before := JSON.stringify(d.to_dict())
	for p in GameFamilyHome.people(d):
		GameTalk.talk(d, _who(d, p["name"]), 10.0)
		GameTalk.reply(d, _who(d, p["name"]), "kin_self", 10.0)
	ok(JSON.stringify(d.to_dict()) == before, "talk changes nothing")
	ok(GameTalk.talk(d, {"id": "kin:none", "job": "x"}, 10.0)["ok"] == false, "one no longer there says nothing")


func _offers(d: GameDynasty, name: String) -> Array:
	return GameFamilyHome.choices(d, _who(d, name)).map(func(c): return c["id"])


func test_actions() -> void:
	var d := _family()
	d.heir.age = 20.0
	ok("kin_teach" not in _offers(d, "Mira"), "a young heir has no year of teaching to give")
	d.heir.age = d.heir.midlife_age() + 1.0
	ok(_offers(d, "Mira") == ["kin_home", "kin_self", "kin_teach", "kin_name", "kin_want"], "a child may be taught, named heir, and asked what they want: %s" % str(_offers(d, "Mira")))
	ok(_offers(d, "Odo").is_empty(), "a babe is only looked at")
	ok(_offers(d, d.heir.spouse.name) == ["kin_home", "kin_self", "kin_sit"], "the family is sat down through the spouse")
	# each is the panels' own deed: the same game done either way comes out the same
	for act in [["kin_teach", func(x): GameLife.mentor(x, 0), "Mira"], ["kin_name", func(x): GameFamilyDrama.name_heir(x, x.heir.children[0]), "Mira"], ["kin_sit", func(x): GameFamilyDrama.sit_down(x), d.heir.spouse.name]]:
		var a := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		var b := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		var r := GameTalk.reply(a, _who(a, act[2]), act[0], 10.0)
		act[1].call(b)
		ok(r["ok"] and r["changed"] and r["text"] != "", "%s is done" % act[0])
		ok(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "%s is the panel's own deed, no more" % act[0])
	GameTalk.reply(d, _who(d, "Mira"), "kin_name", 10.0)
	ok("kin_name" not in _offers(d, "Corin") and not GameTalk.reply(d, _who(d, "Corin"), "kin_name", 10.0)["ok"], "and no more often than the panel allows")
	d.bloodline["drama"]["matches"] = [{"id": d.heir.children[1].id, "kind": "rival", "house": GameRivals.ids()[0], "terms": "peace", "gold": 0, "heart": "resent", "year": 9}]
	ok("kin_hear" in _offers(d, "Corin"), "one promised against their will can be heard out")
	var gold := d.heir.gold
	GameTalk.reply(d, _who(d, "Corin"), "kin_hear", 10.0)
	ok(d.heir.gold == gold - GameFamilyDrama.hear_cost(d) and "kin_hear" not in _offers(d, "Corin"), "for the panel's price, once")


# ---------------------------------------------------------------- an alarm

func test_alarm() -> void:
	var d := _family()
	_hour(d, 10.0)
	_warm(d)
	var sb := GameSandbox.start(d)
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	var b := GameFamilyHome.house()
	sb.heir = b["door"] + Vector2i(0, 1)
	var out := GameFamilyHome.walkers_near(d, float(b["door"].x), float(b["door"].y), 40.0, GameDay.hour(d))
	ok(not out.is_empty(), "somebody of the family is out")
	if out.is_empty():
		return
	var id: String = out[0]["id"]
	var hp := d.heir.children.map(func(c): return c.hp)
	var a := GameBehaviour.new_agent(9000, "wolf", float(out[0]["x"]) + 2.0, float(out[0]["z"]))
	a["level"] = 60
	sb.creatures = [a]
	GameTownAlarm._of(d)["foes"][9000] = {"uid": 9000, "id": "wolf", "level": 60, "x": a["x"], "z": a["z"], "state": "feared", "t": 0, "hit": -1000, "called": true, "trail": []}
	d.town_alarm["town"] = GameTownAlarm.town_near(sb)
	var states := {}
	var said := false
	for i in 400:
		sb.tick += 1
		GameTownAlarm.tick(sb)
		d.world_seconds += float(GameSandbox.setting("tick_seconds")) * 0.2
		var r: Dictionary = d.town_alarm.get("who", {}).get(id, {})
		if r.is_empty():
			continue
		states[r["state"]] = true
		if r["state"] == "flee" and not said:
			said = true
			var t := GameTalk.talk(d, _who(d, GameFamilyHome.person(d, id)["name"]), GameDay.hour(d))
			ok(t["choices"].is_empty() and t["bare"] != "", "one who runs has a short word and no more")
		if r["state"] == "in":
			break
	ok(states.has("flee") and states.has("in"), "they run home and are in: %s" % str(states.keys()))
	ok(not GameVillagers.walkers_near(d, float(b["door"].x), float(b["door"].y), 40.0, GameDay.hour(d)).any(func(w): return w["id"] == id), "and out of the street")
	ok(d.heir.children.map(func(c): return c.hp) == hp, "nobody of them is hurt")
	ok(not sb.creatures.any(func(c): return str(c["uid"]).begins_with("kin")), "none of them is anything to fight")
	d._die("a wolf")
	d.choose_heir(0)
	GameFamilyHome.people(d)
	ok(not (d.town_alarm.get("who", {}) as Dictionary).keys().any(func(k): return str(k).begins_with("kin:") and GameFamilyHome.person(d, k).is_empty()), "nobody of the old household is left running")


# ---------------------------------------------------------------- the homecoming, the save, the house

func test_homecoming() -> void:
	var d := _family()
	_hour(d, 10.0)
	var sb := GameSandbox.start(d)
	var door: Vector2i = GameFamilyHome.house()["door"]
	sb.heir = door + Vector2i(200, 0)
	GameFamilyHome.note(sb)
	ok(d.homecoming.is_empty(), "nothing is noted before the heir has been home")
	sb.heir = door
	GameFamilyHome.note(sb)
	ok(int(d.homecoming["heir"]) == d.heir.id and GameFamilyHome.away_words(d) == "", "the heir is at home")
	for days in [2, 9]:
		sb.heir = door + Vector2i(200, 0)
		GameFamilyHome.note(sb)
		d.world_seconds += float(GameDay.setting("day_seconds")) * days
		sb.heir = door
		GameFamilyHome.note(sb)
		ok(GameFamilyHome.away_words(d) == ("" if days == 2 else "9 days"), "%d days away: '%s'" % [days, GameFamilyHome.away_words(d)])
	d.heir.full_heal()
	ok(_events(d) == ["home"] and "9 days" in GameTalk.talk(d, _who(d, d.heir.spouse.name), 10.0)["text"], "and the family says so")
	d.world_seconds += float(GameDay.setting("day_seconds")) * 3
	ok(GameFamilyHome.away_words(d) == "", "for a day or two")
	d.world_seconds += float(GameDay.setting("day_seconds")) * 30
	GameFamilyHome.note(sb)
	ok(GameFamilyHome.away_words(d) == "", "one who stayed at home has not been away")
	d.homecoming["out"] = true
	d.world.year += 2.0
	GameFamilyHome.note(sb)
	ok(GameFamilyHome.away_words(d) == "2 years", "years away are told in years")
	d._die("a fall")
	d.choose_heir(0)
	ok(GameFamilyHome.away_words(d) == "", "the next heir has not been away")


func test_save() -> void:
	var d := _fresh()
	ok(not d.to_dict().has("homecoming"), "a house without a family saves as before")
	d = _family()
	d.homecoming = {"heir": d.heir.id, "day": 9, "year": 4, "out": false, "days": 9, "years": 0, "back": 9, "back_year": 4}
	var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(e.homecoming == d.homecoming and _names(e) == _names(d), "the family and the homecoming come back from a save")
	for junk in [null, 5, "x", [], {"heir": "x"}, {"heir": 1, "day": INF, "year": 1}, {"heir": 1, "day": 1}]:
		ok(GameFamilyHome.load_homecoming(junk) == {}, "%s is no homecoming" % str(junk))
	ok(GameFamilyHome.load_homecoming({"heir": 1.0, "day": 2.0, "year": 3.0, "out": 1, "back": "x"}) == {"heir": 1, "day": 2, "year": 3, "out": false}, "half of one is made safe")
	var old := d.to_dict()
	old.erase("homecoming")
	old.erase("bloodline")
	old.erase("family_gen")
	ok(GameFamilyHome.people(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(old)))).size() == 5, "an old save's family is at home")


func test_inside() -> void:
	var d := _family()
	_hour(d, 12.4)
	_warm(d)
	var sb := GameSandbox.start(d)
	sb.creatures = []
	sb.companions = []
	sb.heir = GameFamilyHome.house()["door"]
	sb.use()
	ok(sb.space == GameGoal.house_space(), "the heir goes in by the family's door")
	var p: Dictionary = GameFamilyHome.indoors(d)[0]
	sb.heir = p["cell"] + Vector2i(0, 1)
	var r := sb.use()
	ok(r.has("who") and GameFamilyHome.is_kin(r["who"]) and not (r["choices"] as Array).is_empty(), "and talks to one at table")
	_hour(d, 23.5)
	sb.heir = Vector2i(-1, 4)
	ok(GameFamilyHome.beside(d, sb.space, sb.heir).is_empty() and not sb.use().has("who"), "the bedroom is for the heir's rest, whoever sleeps there")


# ---------------------------------------------------------------- the screen

func test_screen(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	var app: Node = GameApp.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	app.dynasty = _family()
	var d: GameDynasty = app.dynasty
	_hour(d, 10.0)
	_warm(d)
	app.show_sandbox()
	var scr: Control = app.current
	scr.set_process(false)
	scr.sb.creatures = []
	scr.sb.companions = []
	scr.sb.heir = GameFamilyHome.house()["door"] + Vector2i(1, 1)
	scr._warm_figures()
	for turn in (4 if view == "25d" else 1):
		if view == "25d":
			scr.camera.turns = turn
			scr.view3d.turn_to(turn, true)
		await _frame(scr)
		var out := GameFamilyHome.walkers_near(d, float(scr.sb.heir.x), float(scr.sb.heir.y), 20.0, GameDay.hour(d))
		ok(out.size() >= 3 and out.all(func(w): return scr._bubble_pos.has(w["id"])), "%s turn %d: those out of doors are drawn" % [view, turn])
		var names := FamilyArt.names(d, scr._bubble_pos, {}, Vector2(640, 380), 1000.0)
		ok(names.size() == scr._bubble_pos.keys().filter(func(k): return str(k).begins_with("kin:")).size(), "%s: each with their name" % view)
		for i in names.size():
			for j in i:
				ok(not (names[i]["box"] as Rect2).intersects(names[j]["box"]), "%s: names do not lie over each other" % view)
	ok(FamilyArt.names(d, {"v:1": Vector2.ZERO}, {}, Vector2.ZERO, 40.0).is_empty(), "%s: a townsman has no such name" % view)
	var who := _who(d, "Mira")
	d.heir.age = d.heir.midlife_age() + 1.0
	scr._open_talk(GameTalk.talk(d, who, 10.0))
	await process_frame
	var panel: Control = null
	for n in scr.find_children("*", "Control", true, false):
		if n.get_script() == TalkPanel:
			panel = n
	ok(panel != null, "%s: talking opens the talk panel" % view)
	if panel != null:
		var labels := panel.find_children("*", "Button", true, false).map(func(x): return str(x.text))
		ok(labels.any(func(l): return "Mentor Mira" in l) and "How are you?" in labels, "%s: with what may be asked and done: %s" % [view, str(labels)])
		panel._ask("kin_name")
		ok(GameFamilyDrama.favoured(d) == d.heir.children[0], "%s: a deed over the panel is done" % view)
		var kept := GameDynasty.from_dict(JSON.parse_string(FileAccess.get_file_as_string(GameDynasty.save_path)))
		ok(kept != null and GameFamilyDrama.favoured(kept) != null and GameFamilyDrama.favoured(kept).name == "Mira", "%s: and kept" % view)
		panel.queue_free()
	_hour(d, 18.6)
	scr.sb.heir = GameFamilyHome.house()["door"]
	scr._use()
	await _frame(scr)
	ok(scr.sb.space == GameGoal.house_space() and GameFamilyHome.indoors(d).all(func(p): return scr._bubble_pos.has(p["id"])), "%s: at supper all are drawn in the kitchen" % view)
	_hour(d, 23.0)
	await _frame(scr)
	ok(GameFamilyHome.indoors(d).all(func(p): return p["asleep"] and scr._bubble_pos.has(p["id"])), "%s: and at night in their beds" % view)
	app.queue_free()
	await process_frame


func _frame(scr: Control) -> void:
	scr._process(0.0)
	scr.queue_redraw()
	scr.overlay.queue_redraw()
	await process_frame
	await process_frame
