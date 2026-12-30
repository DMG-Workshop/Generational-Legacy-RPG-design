## Mounts in the underworld (GameUnderMount, data/creatures/mount.json): which come down with the heir and which wait above and why; riding below
## gives its pace, its days, its carry and its training, indoors and dungeons still none; a beast that cannot bear daylight waits below and gives
## nothing above; the herds graze on open ground in many worlds and hunt nobody; taming below; a lent mount under a companion; and a save made in
## the saddle below, a fight there, an heir's end there.
## Run: godot --headless --path . -s res://tests/test_game_under_mounts.gd
extends SceneTree

const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const M := preload("res://core/game/game_under_mount.gd")
const SEEDS := 60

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
	ok(M.validate().is_empty() and GameMount.validate().is_empty(), "the data holds: %s %s" % [str(M.validate()), str(GameMount.validate())])
	test_who_comes()
	test_riding_below()
	test_only_below()
	test_herds()
	test_taming()
	test_companions()
	test_saves_and_ends()
	test_validator()
	print("under mounts tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
	d.pending_event = {}
	d.heir.gold = 5000
	d.house[GameHouse.RANCH] = 4
	d.heir.inventory.append(str(GameMount.setting("tack")))
	return d


func _mount(d: GameDynasty, species: String, saddle: bool = true) -> Dictionary:
	var e := GameRoster.add(d, species, "Rook")
	e["age"] = GameRanch.adult_at(e) - 0.1
	e["stage"] = "adult"
	e["mood"] = 80
	if saddle:
		e["mounted"] = true
		GameMount.sync(d)
	return e


func _to_stair(s: GameSandbox) -> void:
	var place := U.stair_dungeon()
	var door: Dictionary = GameSpaces.space("world/" + place)["door"]
	s.outside = Vector2i(int(door["x"]), int(door["z"]))
	var last := GameDungeonFloors.last(place)
	s.change_floor(last, GameDungeonFloors.deep_stair(last), "")


## A sandbox whose heir has gone down the miners' stair. What was said on the way is in `said`.
func _below(d: GameDynasty) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	_to_stair(s)
	s.log.clear()
	s.use()
	s.denizens = []
	return s


func _said(s: GameSandbox, key: String) -> bool:
	var line := GameMount.text(key, {"name": "Rook", "h": s.d.heir.name})
	return s.log.any(func(l): return str(l["text"]).contains(line))


func _stroll(s: GameSandbox, n: int) -> int:
	var steps := 0
	var dir := 0
	for i in n * 4:
		if steps >= n:
			break
		if bool(s.move(L.SIDES[dir].x, L.SIDES[dir].y)["ok"]):
			steps += 1
		else:
			dir = (dir + 1) % 4
		s.denizens = []
	return steps


# ---------------------------------------------------------------- who comes

func test_who_comes() -> void:
	for sp in ["wolf", "frost_wolf", "moss_stag", "stoneback"]:
		var d := _fresh(10)
		var e := _mount(d, sp)
		var s := _below(d)
		ok(U.here(s) and GameMount.riding(s) == e, "a %s comes down" % sp)
		ok(_said(s, "comes_below"), "and it is said")
		s.log.clear()
		U.leave(s, "stair")
		ok(_said(s, "comes_up") and GameMount.riding(s).is_empty() and GameMount.mounted(d) == e, "it climbs up again, and waits outside the dungeon as ever")
	for row in [["horse", "waits_steep"], ["drake", "waits_flier"]]:
		var d := _fresh(10)
		var e := _mount(d, row[0])
		var s := _below(d)
		ok(U.here(s) and GameMount.riding(s).is_empty() and _said(s, row[1]), "a %s waits above, and why is said" % row[0])
		ok(GameMount.pace(s) == 1.0, "the heir walks")
		ok(GameMount.mounted(d) == e, "it is still theirs")
		ok(GameMount.ride_why(d, int(e["id"])) != "" or bool(e["mounted"]), "and nobody saddles another of its kind there")
		e.erase("mounted")
		ok(GameMount.ride_why(d, int(e["id"])) == GameMount.text("no_ride_below", {"name": "Rook"}), "a %s cannot be called down" % row[0])
	var foot := _fresh(10)
	var s := _below(foot)
	ok(not s.log.any(func(l): return str(l["kind"]) == "mount"), "an heir on foot hears nothing of mounts")


# ---------------------------------------------------------------- riding

func test_riding_below() -> void:
	var d := _fresh(11)
	var walk := _below(_fresh(11))
	var e := _mount(d, "wolf")
	ok(d.heir.mount_carry > 0.0, "it carries")
	var s := _below(d)
	ok(d.heir.mount_carry > 0.0, "below as well")
	s.heir = Vector2i(U.cavern(s)["c"])
	walk.heir = s.heir
	U.arrive(s)
	U.arrive(walk)
	ok(GameMount.pace(s) == 1.0, "nobody gallops from a stand")
	_stroll(s, int(GameMount.setting("warmup_steps")) + 2)
	ok(GameMount.pace(s) < 1.0, "then it is quicker (%.2f)" % GameMount.pace(s))
	ok(float(e.get("trained", 0.0)) > 0.0, "and learns by it")
	for x in [s, walk]:
		x.d.world_seconds += 1.0
		GameClock.feed(x.d, 0.5)
	var a := d.world.year + d.clock_carry
	var b: float = walk.d.world.year + walk.d.clock_carry
	ok(_stroll(s, 60) == 60 and _stroll(walk, 60) == 60, "both go sixty tiles")
	var rode := d.world.year + d.clock_carry - a
	var walked: float = walk.d.world.year + walk.d.clock_carry - b
	ok(rode < walked * 0.95 and rode > 0.0, "and the ride costs fewer days (%.4f years against %.4f)" % [rode, walked])
	# digging: the rider gets down to it, and starts from a stand
	for c in L.layout(11, "underground")["caverns"]:
		var found := false
		if str(c["settled"]) != "" or bool(c["lair"]):
			continue
		var from := Vector2i(c["c"])
		for r in 24:
			var t := from + Vector2i(r, 0)
			if GameUnderDig.why_not(d, "underground", t + Vector2i(1, 0)) == "" and L.walkable(GameUnderDig.kind_at(d, "underground", t.x, t.y)):
				U.set_down(s, "underground", t)
				s.denizens = []
				_stroll(s, 1)
				s.heir = t
				s.stride = 50
				ok(bool(s.mine_action(1, 0)["ok"]) and GameMount.pace(s) == 1.0 and GameMount.riding(s) == e, "a rider digs, and sets off again from a stand")
				ok(bool(s.move(1, 0)["ok"]), "and rides into the tunnel")
				found = true
				break
		if found:
			break
	U.set_down(s, "underground", L.spot(11, "underground", "way", "stair")["at"])
	ok(s.dismount()["ok"] and GameMount.riding(s).is_empty(), "the heir gets down")
	ok(GameMount.ride(d, int(e["id"])) != "" and not GameMount.riding(s).is_empty(), "and up again, there below")
	U.leave(s, "stair")
	ok(GameDungeons.is_dungeon(s.space) and GameMount.pace(s) == 1.0, "in a dungeon the heir is on foot, as before")


func test_only_below() -> void:
	var d := _fresh(12)
	var e := _mount(d, "deep_hound", false)
	ok(GameMount.ride_why(d, int(e["id"])) == GameMount.text("no_ride_above", {"name": "Rook"}), "nobody rides a deep hound under the sun, and that is said")
	ok(GameMount.ride(d, int(e["id"])) == "" and GameMount.saddled(d).is_empty(), "nor saddles it there")
	var s := _below(d)
	ok(GameMount.ride_why(d, int(e["id"])) == "", "below it can be ridden")
	GameMount.ride(d, int(e["id"]))
	ok(GameMount.riding(s) == e and d.heir.mount_carry > 0.0, "and carries")
	s.log.clear()
	U.leave(s, "stair")
	ok(_said(s, "stays_below"), "it stays below, and that is said")
	ok(GameMount.mounted(d).is_empty() and d.heir.mount_carry == 0.0 and GameMount.pace(s) == 1.0 and GameMount.saddled(d) == e, "above it gives nothing, and is still the house's")
	var loaded := GameDynasty.from_dict(d.to_save())
	ok(loaded.heir.mount_carry == 0.0 and GameMount.saddled(loaded).size() > 0, "nor after a load")
	s.log.clear()
	s.use()
	ok(U.here(s) and _said(s, "met_below") and GameMount.riding(s) == e and d.heir.mount_carry > 0.0, "back below it is waiting, saddle and all")
	U.leave(s, "stair")
	var wolf := _mount(d, "wolf", false)
	GameMount.ride(d, int(wolf["id"]))
	ok(GameMount.mounted(d) == wolf and not bool(e.get("mounted", false)), "another is saddled above in its place")


# ---------------------------------------------------------------- the herds

func test_herds() -> void:
	var count := 0
	for sv in range(1, SEEDS + 1):
		for band in L.bands():
			var ps := M.places(sv, band)
			count += ps.size()
			var keys := {}
			for p in ps:
				keys[p["key"]] = true
				ok(L.walkable(str(L.block_cells(sv, band, L.block_at(p["at"].x, p["at"].y)).get(GameInterior.key(p["at"].x, p["at"].y), ""))), "seed %d: a herd of %s has open ground" % [sv, p["species"]])
			ok(keys.size() == ps.size(), "each a place of its own")
	ok(count >= SEEDS * 2, "every world has some (%d in %d)" % [count, SEEDS])
	var d := _fresh(13)
	var s := _below(d)
	var p: Dictionary = M.places(13, "underground")[0]
	U.set_down(s, "underground", p["at"])
	var got: Array = s.denizens.filter(func(a): return str(a["id"]) == "stoneback")
	ok(got.size() >= 1 and bool(got[0].get("wild", false)), "a stoneback is there")
	s.denizens = [got[0]]
	d.heir.hp = 3
	var kept: Dictionary = got[0]
	for i in 200:
		s.step()
		s.denizens = [kept]
		ok(GameInterior.passable(s.interior, floori(float(kept["x"])), floori(float(kept["z"]))), "it keeps to open ground") if not GameInterior.passable(s.interior, floori(float(kept["x"])), floori(float(kept["z"]))) else null
		if d.battle != null:
			break
	ok(d.battle == null, "and goes for nobody")
	var lay := hash(L.layout(13, "underground"))
	M.reset()
	M.places(13, "underground")
	ok(hash(L.layout(13, "underground")) == lay, "nothing of the plan changes for them")


func test_taming() -> void:
	var tamed := {"stoneback": 0, "deep_hound": 0}
	for sv in range(70, 82):
		for sp in tamed:
			var d := _fresh(sv)
			var s := _below(d)
			var band := "underground" if sp == "stoneback" else "deep"
			var key := ""
			if sp == "stoneback":
				U.set_down(s, band, M.places(sv, band)[0]["at"])
			else:
				for q in L.layout(sv, band)["spots"]:
					if str(q["kind"]) == "post":
						U.set_down(s, band, q["at"])
						if s.denizens.any(func(a): return str(a["id"]) == sp):
							break
			var near: Array = s.denizens.filter(func(a): return str(a["id"]) == sp)
			if near.is_empty():
				continue
			var a: Dictionary = near[0]
			key = str(a["key"])
			s.denizens = [a]
			s.heir = Vector2i(floori(float(a["x"])), floori(float(a["z"])))
			d.battle = null
			ok(not bool(s.tame(sp)["ok"]) , "seed %d: no bait, no taming" % sv)
			GameCraft.add_material(d, str(GameMount.setting("bait")), 5)
			ok(not s.name_at(float(a["x"]), float(a["z"])).is_empty() and s.thing_actions(s.name_at(float(a["x"]), float(a["z"]))).any(func(o): return str(o["id"]) == "tame"), "a click on it offers to tame it")
			var before := d.rng.state
			var other := GameDynasty.from_dict(d.to_save())
			for i in 5:
				var r := s.tame(sp)
				if not bool(r["ok"]):
					break
				if bool(r["tamed"]):
					tamed[sp] += 1
					var e: Dictionary = d.roster.back()
					ok(str(e["species"]) == sp and bool(e["tamed"]) and GameMount.ride_why(d, int(e["id"])) == "", "it joins the ranch grown, and can be ridden at once")
					ok(U.marked(d, "k", band, key) and not s.denizens.has(a), "and is gone from its place")
					U.set_down(s, band, s.heir)
					ok(not s.denizens.any(func(o): return str(o.get("key", "")) == key), "also when the heir comes back")
					var again := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
					ok(U.marked(again, "k", band, key) and again.roster.size() == d.roster.size(), "and after a load")
					break
			ok(d.rng.state == before, "without the dynasty's dice")
			ok(other.roster.size() == 0 or other.roster.size() == d.roster.size(), "nothing else changed")
	print("  tamed in 12 worlds: %s" % str(tamed))
	ok(tamed["stoneback"] >= 5 and tamed["deep_hound"] >= 2, "with five baits it often works (%s)" % str(tamed))
	# Use, with nothing else to use, tempts it
	var d := _fresh(75)
	var s := _below(d)
	U.set_down(s, "underground", M.places(75, "underground")[0]["at"])
	s.denizens = s.denizens.filter(func(a): return str(a["id"]) == "stoneback")
	ok(U.hint(s).contains("Stoneback") or U.hint(s).contains("stoneback"), "the hint says one is near (%s)" % U.hint(s))
	GameCraft.add_material(d, str(GameMount.setting("bait")), 1)
	ok(bool(s.use()["ok"]) and GameCraft.have(d, str(GameMount.setting("bait"))) == 0, "and Use tempts it")


# ---------------------------------------------------------------- companions, saves, ends

func test_companions() -> void:
	var d := _fresh(14)
	d.house[GameHouse.RANCH] = 5
	d.party.members.append({"id": "bren_cask", "name": GameParty.def("bren_cask")["name"], "hp": 9999, "mp": 0, "level": 40, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	var e := _mount(d, "stoneback", false)
	e["rider"] = "bren_cask"
	var s := _below(d)
	ok(not GameMount.steed_of(d, "bren_cask").is_empty(), "a companion's stoneback comes down under them")
	U.set_down(s, "underground", Vector2i(U.cavern(s)["c"]))
	s.denizens = []
	for i in 30:
		_stroll(s, 1)
		s.step()
	ok(s.companions.all(func(a): return s.floor_ok(float(a["x"]), float(a["z"])) and not (a.get("steed", {}) as Dictionary).is_empty()), "they ride there, on ground they can stand on")
	e["species"] = "horse"
	ok(GameMount.steed_of(d, "bren_cask").is_empty() and not GameMount.ridden_by(d, "bren_cask").is_empty(), "a horse waits above for them")
	ok(GameMount.lend_why(d, int(e["id"]), "bren_cask") != "", "and none is lent there")
	e["species"] = "deep_hound"
	U.leave(s, "stair")
	ok(GameMount.steed_of(d, "bren_cask").is_empty(), "a deep hound carries nobody above")


func test_saves_and_ends() -> void:
	for sp in ["wolf", "deep_hound"]:
		var d := _fresh(15)
		var e := _mount(d, sp)
		var s := _below(d)
		s.heir = Vector2i(U.cavern(s)["c"])
		U.arrive(s)
		U.note(s)
		var here := s.heir
		var again := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
		ok(again.heir.mount_carry > 0.0 and absf(again.heir.mount_carry - d.heir.mount_carry) < 0.001, "a %s ridden below still carries after a load" % sp)
		var t := GameSandbox.start(again)
		ok(U.here(t) and t.heir == here and str(GameMount.riding(t).get("species", "")) == sp, "and the heir is found in the saddle")
		# the heir's end below: the mount is the house's still, unsaddled or saddled just as after a death above
		var up := _fresh(15)
		_mount(up, sp)
		for x in [again, up]:
			x.found_family()
			x.pending_event = {}
			x._die("battle")
			GameSandbox.start(x).step(2)
			ok(x.state == "succession" and not x.candidates.is_empty(), "somebody follows them")
			x.choose_heir(0)
			x.pending_event = {}
		var u := GameSandbox.start(again)
		ok(not U.here(u) and again.roster.size() == 1 and up.roster.size() == 1, "an heir after them stands above, and the mount is kept")
		ok(again.heir.mount_carry == up.heir.mount_carry and bool(again.roster[0].get("mounted", false)) == bool(up.roster[0].get("mounted", false)), "just as after a death above ground")
		if sp == "deep_hound":
			ok(again.heir.mount_carry == 0.0, "(and a deep hound gives nothing there)")
	# a fight below in the saddle ends with the heir in it
	var d := _fresh(16)
	var e := _mount(d, "wolf")
	var s := _below(d)
	var foe := GameBehaviour.new_agent(900, "cave_lurker", s.heir.x + 0.5, s.heir.y + 0.5)
	foe.merge({"key": "p_x", "room": "floor", "boss": false, "level": 1})
	s.denizens = [foe]
	for i in 60:
		s.step()
		if d.battle != null:
			break
	ok(d.battle != null, "a rider is set upon")
	d.battle = null
	var t := GameSandbox.start(d)
	ok(U.here(t) and GameMount.riding(t) == e, "and is in the saddle after it")


func test_validator() -> void:
	var saved: Dictionary = GameMount._cache
	for change in [func(c): c["mounts"]["drake"]["below"] = true, func(c): c["mounts"]["horse"].erase("waits"), func(c): c["mounts"]["deep_hound"].erase("below"), func(c): c["herds"]["horse"] = {"band": "underground", "lands": ["halls"], "count": 1},
			func(c): c["herds"]["stoneback"]["band"] = "attic", func(c): c["herds"]["deep_hound"] = {"band": "deep", "lands": ["darkrock"], "count": 1}, func(c): c["text"].erase("comes_below")]:
		GameMount._cache = saved.duplicate(true)
		change.call(GameMount._cache)
		ok(not M.validate().is_empty(), "a mistake in the data is found")
	GameMount._cache = saved
