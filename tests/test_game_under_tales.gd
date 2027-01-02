## The second hold of the underworld and the errands of several steps (GameUnderAnnex, GameUnderTales; data/world/under_hold.json): over 60 seeds the
## ground that was there before is what it was, letter for letter (tests/fixtures/under_old_ground.json, made before the hold was), the new hall is
## reached on foot and lies on nothing; every errand played to each of its endings, through a save and to an heir who comes after at every step;
## damaged records mended; the six older errands in every state; the two holds' bond, the haul road, the glassblowers' trade against the shops
## above, the Listening Glass, the lamp and the replay. Prints what the errands pay for a step beside the older ones.
## Run: godot --headless --path . -s res://tests/test_game_under_tales.gd
extends SceneTree

const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const F := preload("res://core/game/game_under_folk.gd")
const T := preload("res://core/game/game_under_tales.gd")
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
	ok(T.validate().is_empty(), "the data holds: %s" % str(T.validate()))
	ok(GameUnderAnnex.validate().is_empty(), "and that of the added ground: %s" % str(GameUnderAnnex.validate()))
	test_old_ground()
	test_new_hall()
	test_every_ending()
	test_junk()
	test_older_errands()
	test_order()
	test_bond_and_road()
	test_trade()
	test_glass_and_lamp()
	test_old_save()
	test_where_it_leads()
	test_replay()
	test_validator()
	print_pay()
	print("under tales tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
	d.pending_event = {}
	d.heir.gold = 5000
	return d


func _stepped() -> Array:
	return U.data()["errands"].keys().filter(func(id): return T.stepped(str(id)))


func _asker(id: String) -> String:
	for who in U.data()["folk"]:
		if id in F.def(who).get("errands", []):
			return str(who)
	return ""


func _do(d: GameDynasty, who: String, id: String) -> Dictionary:
	return U.command(d, {"do": "folk", "who": who, "id": id})


## A sandbox whose heir stands beside somebody or something below.
func _beside(d: GameDynasty, band: String, kind: String, id: String) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	var at: Vector2i = L.spot(d.seed_value, band, kind, id)["at"]
	for a in L.SIDES:
		if L.walkable(str(L.block_cells(d.seed_value, band, L.block_at(at.x + a.x, at.y + a.y)).get(GameInterior.key(at.x + a.x, at.y + a.y), ""))):
			U.set_down(s, band, at + a)
			break
	s.denizens = []
	return s


# ---------------------------------------------------------------- the ground

func _cells(sv: int, lay: Dictionary) -> Array:
	var rows: Array = []
	var n := int(L.setting("block"))
	for z in ceili(float(lay["size"].y) / n):
		for x in ceili(float(lay["size"].x) / n):
			var c := L._make_block(sv, lay, Vector2i(x, z))
			var ks := c.keys()
			ks.sort()
			rows.append(ks.map(func(k): return [k, c[k]]))
	return rows


func _flat(rows: Array) -> Dictionary:
	var out := {}
	for r in rows:
		for c in r:
			out[c[0]] = c[1]
	return out


func test_old_ground() -> void:
	var was: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/under_old_ground.json"))
	var other: Array = []
	var lost: Array = []
	for sv in range(1, SEEDS + 1):
		for band in ["underground", "deep"]:   # (the two there were)
			var plain := L._make(sv, band, true)
			var rows := _cells(sv, plain)
			var now := JSON.stringify(rows).sha256_text().left(8) + JSON.stringify([plain["caverns"], plain["passages"], plain["spots"], plain["houses"]].map(func(x): return str(x))).sha256_text().left(8)
			if now != str(was[band][sv - 1]):
				other.append([sv, band])
			var full := L.layout(sv, band)
			for k in ["caverns", "passages", "spots", "houses"]:
				if str((full[k] as Array).slice(0, (plain[k] as Array).size())) != str(plain[k]):
					lost.append([sv, band, k])
			if band != "deep":
				ok(str(full["caverns"]) == str(plain["caverns"]) and full["size"] == plain["size"], "seed %d: nothing is added to the upper band" % sv)
				continue
			var a := _flat(rows)
			var b := _flat(_cells(sv, full))
			for k in a:
				if a[k] != b.get(k) and not (str(a[k]).begins_with("ub_rock") and b.has(k) and not str(b[k]).begins_with("ub_rock")):   # (rock may be cut for the passage, and nothing else)
					lost.append([sv, k, a[k], b.get(k)])
	ok(other.is_empty(), "over %d seeds the old plan and ground are what they were before the second hold: %s" % [SEEDS, str(other.slice(0, 5))])
	ok(lost.is_empty(), "and with the hold there, only rock has been cut: %s" % str(lost.slice(0, 5)))


func test_new_hall() -> void:
	var bad: Array = []
	var fewest := 99
	for sv in range(1, SEEDS + 1):
		var lay := L.layout(sv, "deep")
		var cells := _flat(_cells(sv, lay))
		var seen := {L.spot(sv, "deep", "way", "up")["at"]: true}
		var queue: Array = seen.keys()
		while not queue.is_empty():
			var t: Vector2i = queue.pop_back()
			for s in L.SIDES:
				var q: Vector2i = t + s
				if not seen.has(q) and L.walkable(str(cells.get(GameInterior.key(q.x, q.y), ""))):
					seen[q] = true
					queue.append(q)
		var hall: Dictionary = lay["caverns"][-1]
		if not hall.has("added") or str(hall["land"]) != "still" or not seen.has(Vector2i(hall["c"])):
			bad.append([sv, "the hall"])
		if Vector2(hall["c"]).y - float(hall["r"]) * 1.24 < float(lay["core"].y) - 1.0:
			bad.append([sv, "over the old edge"])
		var spots: Array = (lay["spots"] as Array).filter(func(s): return int(s["cavern"]) == int(hall["i"]))
		var at := {}
		for s in spots:
			at[s["at"]] = true
			if not L.SIDES.any(func(o): return seen.has(s["at"] + o)):
				bad.append([sv, s["id"]])
			if str(s["kind"]) not in ["folk", "thing"]:
				bad.append([sv, "a post or a node in the hall", s["id"]])
		if spots.size() != 7 or at.size() != 7:
			bad.append([sv, "somebody is missing, or stands on somebody"])
		var houses: Array = (lay["houses"] as Array).filter(func(h): return (h as Rect2i).position.y >= int(lay["core"].y))
		fewest = mini(fewest, houses.size())
		for h in houses:
			for z in range(h.position.y, h.end.y):
				for x in range(h.position.x, h.end.x):
					if not str(cells.get(GameInterior.key(x, z), "")).begins_with("ub_house"):
						bad.append([sv, "a house on something", h])
		L.forget_blocks()
	ok(bad.is_empty(), "over %d seeds the second hold is there and all of it is walked to: %s" % [SEEDS, str(bad.slice(0, 6))])
	ok(fewest >= 6, "with %d houses at the least" % fewest)


# ---------------------------------------------------------------- the errands

## Through a save, and then to the next heir.
func _hand_on(d: GameDynasty) -> GameDynasty:
	var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(str(e.under.get("errands", {})) == str(d.under.get("errands", {})), "a save keeps the errands as they are: %s" % str(e.under.get("errands", {})))
	e.found_family()
	e.pending_event = {}
	e._die("battle")
	if not e.candidates.is_empty():
		e.choose_heir(0)
	e.pending_event = {}
	ok(e.state == "life" and e.gen == d.gen + 1, "somebody comes after")
	e.heir.gold = 5000
	return e


## Does the step an errand is at. `choice` for a step with a choice.
func _step(d: GameDynasty, id: String, choice: String) -> Dictionary:
	var s := T.step(d, id)
	match str(s["kind"]):
		"kill":
			ok(T.on_kill(d, "nobody").is_empty(), "something else killed is not counted")
			for i in T.need(s):
				ok(T.progress(d, id) == i, "%s counts %d" % [id, i])
				ok(T.on_kill(d, str(s["targets"][i % (s["targets"] as Array).size()])).size() == 1, "and tells it")
			return {}
		"go":
			var t := T.target(d, id)
			ok(str(t["kind"]) == "mark" and str(t["id"]) == str(s["mark"]), "%s leads to %s" % [id, s["mark"]])
			var sb := _beside(d, str(t["band"]), "mark", str(s["mark"]))
			ok(T.hint(sb).contains(T.words(d, id)) or T.taken(d).size() > 1, "the hint names it: %s" % T.hint(sb))
			ok(str(sb.use()["text"]).contains(str(s["say"])), "%s: what is seen there is told" % id)
			return {}
	var who := str(s["who"])
	var opt := "step:" + id + (":" + choice if s.has("choices") else "")
	for other in U.data()["folk"]:
		if other != who:
			ok(not bool(_do(d, str(other), opt)["ok"]), "%s is not done with %s" % [id, other])
	if str(s["kind"]) == "bring":
		GameCraft.add_material(d, str(s["material"]), -GameCraft.have(d, str(s["material"])))
		ok(not bool(_do(d, who, opt)["ok"]), "%s waits for what was asked" % id)
		ok(T.target(d, id).is_empty(), "and leads nowhere till then")
		GameCraft.add_material(d, str(s["material"]), int(s["count"]) + 1)
	ok(str(T.target(d, id)["id"]) == who, "%s leads to %s" % [id, who])
	ok(T.sign_of(d, who) == GameNpcQuests.DONE, "%s has a sign over their head" % who)
	var sb := _beside(d, str(T.target(d, id)["band"]), "folk", who)
	ok(str(sb.use().get("folk", "")) == who, "and can be spoken to")
	d.pending_event = {}
	var r := _do(d, who, opt)
	ok(bool(r["ok"]), "%s: %s" % [opt, str(r["lines"])])
	if str(s["kind"]) == "bring":
		ok(GameCraft.have(d, str(s["material"])) == 1, "what was brought is handed over, and no more")
	return r


func test_every_ending() -> void:
	for id in _stepped():
		var ways: Array = F.errand(id)["endings"].keys()
		for way in ways:
			for passed_on in [false, true]:
				var d := _fresh(31)
				for before in F.errand(id).get("after_any", []).slice(0, 1):
					F._put(d, str(before), "done", 1)
					if F.errand(str(before)).has("steps"):
						d.under["errands"][before]["pick"] = F.errand(str(before))["endings"].keys()[0]
				for before in F.def(_asker(id))["errands"]:
					if before == id:
						break
					F._put(d, str(before), "done", 1)
				var who := _asker(id)
				for need in F.errand(id).get("needs", []):   # (the wyrm must be dead first)
					ok(T.sign_of(d, who) != GameNpcQuests.OFFER, "%s waits for %s" % [id, need])
					U.find(d, str(need))
				ok(T.sign_of(d, who) == GameNpcQuests.OFFER and F.line(d, who).contains(str(F.errand(id)["ask"])), "%s asks for %s" % [who, id])
				ok(bool(_do(d, who, "take:" + id)["ok"]) and not bool(_do(d, who, "take:" + id)["ok"]), "%s is taken once" % id)
				var n := 0
				var said := {}
				var r := {}
				var paid := d.heir.gold
				while F.state(d, id) == "taken" and n < 12:
					if passed_on:
						d = _hand_on(d)
					n += 1
					ok(int(T.count(d, id)[0]) == n and not said.has(T.line(d, id)), "step %d: %s" % [n, T.line(d, id)])
					said[T.line(d, id)] = true
					paid = d.heir.gold
					r = _step(d, id, way)
				ok(F.state(d, id) == "done" and n >= 3, "%s ends as \"%s\" after %d steps" % [id, way, n])
				ok(str(r.get("lines", [])).contains(str(F.errand(id)["endings"][way]["thanks"]).left(20)), "with its own words")
				ok(d.heir.gold - paid == T.gold(d, id, way), "and is paid %d" % (d.heir.gold - paid))
				var row: Dictionary = d.under["errands"][id]
				ok(row.size() <= 3 and str(row.get("pick", "end")) == way, "what is kept of it is small: %s" % str(row))
				ok(not bool(_do(d, who, "take:" + id)["ok"]), "it is not asked for again")
				var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
				ok(T.bond(e) == T.bond(d) and str(e.under["errands"]) == str(d.under["errands"]), "and a save keeps how it ended")


func test_junk() -> void:
	for id in _stepped():
		var steps: Array = F.errand(id)["steps"]
		var good := {}   # every record the game itself can come to
		for junk in [null, NAN, INF, -5, 999, 1.5, "x", [], {}, true]:
			for st in ["taken", "done"]:
				for pick in [null, "nobody", 4, F.errand(id)["endings"].keys()[0], F.errand(id)["endings"].keys()[-1]]:
					for step in [junk, 0, 1, 2, steps.size() - 1]:
						var d := _fresh(5)
						d.under = U.load_state({"errands": {id: {"state": st, "progress": junk, "step": step, "pick": pick}}})
						var row: Dictionary = d.under["errands"][id]
						good[str(row)] = true
						var again := U.load_state(JSON.parse_string(JSON.stringify(d.under)))
						ok(str(again) == str(d.under), "%s: mended once is mended: %s" % [id, str(row)])
						if str(row["state"]) == "taken":
							var s := T.step(d, id)
							ok(not s.is_empty() and str(s.get("if", T.pick(d, id))) == T.pick(d, id) and T.progress(d, id) <= T.need(s) and T.line(d, id) != "", "%s goes on from %s" % [id, str(row)])
						else:
							ok(not (steps.any(func(s): return s.has("choices"))) or T.pick(d, id) in F.errand(id)["endings"], "%s is done in a way there is" % id)
		ok(good.size() >= steps.size(), "%s: %d records come out of it" % [id, good.size()])
	ok(U.load_state({"errands": {"letter_home": {"state": 4}, "long_quarrel": 3, "camp_lost": {}}}).is_empty(), "nonsense is dropped")


func test_older_errands() -> void:
	var before := {"hold_beasts": {"state": "taken", "progress": 2}, "hold_wyrm": {"state": "taken", "progress": 0}, "hold_crystal": {"state": "done", "progress": 1}, "hold_older": {"state": "taken", "progress": 0}, "camp_herb": {"state": "taken", "progress": 0}, "camp_boat": {"state": "done", "progress": 1}}
	var d := _fresh(8)
	d.under = U.load_state({"errands": before.duplicate(true)})
	ok(str(d.under["errands"]) == str(before), "the six older errands load as they were saved")
	ok(T.taken(d).all(func(id): return T.line(d, id) != "" and not F.asks(id).is_empty()), "each has its line")
	ok(str(T.target(d, "hold_older")["id"]) == "older_door", "one that seeks a landmark is marked there")
	ok(T.target(d, "hold_beasts").is_empty(), "a hunt is marked nowhere")
	for i in 20:
		F.on_kill(d, str(F.errand("hold_beasts")["targets"][0]))
	ok(str(T.target(d, "hold_beasts")["id"]) == "hold_warden" and T.sign_of(d, "hold_warden") == GameNpcQuests.DONE, "until it is done, and then at who asked for it")
	ok(bool(_do(d, "hold_warden", "pay:hold_beasts")["ok"]), "and is paid as ever")


func test_order() -> void:
	var d := _fresh(9)
	ok(F.errand_of(d, "still_speaker") == "" and T.sign_of(d, "still_speaker") == "" and F.line(d, "still_speaker") == str(F.def("still_speaker")["wait"]), "Ilvi waits until the house has done something for the hold")
	ok(not bool(_do(d, "still_speaker", "take:long_quarrel")["ok"]), "and it cannot be taken before")
	F._put(d, "lamp_glass", "done", 1)
	ok(bool(_do(d, "still_speaker", "take:long_quarrel")["ok"]), "then it can")
	ok(F.errand_of(_fresh(9), "hold_keeper") != "", "Old Hodd has something to ask")


func _done(d: GameDynasty, id: String, way: String) -> void:
	F._put(d, id, "done", 1)
	if way != "end":
		d.under["errands"][id]["pick"] = way


func test_bond_and_road() -> void:
	var d := _fresh(10)
	ok(T.bond(d) == 0 and not T.road_open(d, "haul"), "the holds do not speak at first")
	ok(T.standing_line(d, "hold_warden") == "", "and a house that has not been there hears nothing of it")
	_done(d, "letter_home", "home")
	_done(d, "lamp_glass", "end")
	var warm := T.bond(d)
	ok(warm > 0 and T.bond_name(d) != T.bond_name(_fresh(10)), "errands bring them closer: %s" % T.standing_line(d, "hold_warden"))
	var angry := GameDynasty.from_dict(d.to_save())
	_done(d, "long_quarrel", "peace")
	_done(angry, "long_quarrel", "blame")
	ok(T.bond(d) > warm and T.bond(angry) < warm, "the long quarrel ends one way or the other: %d, %d" % [T.bond(d), T.bond(angry)])
	ok(T.road_open(d, "haul") and not T.road_open(angry, "haul"), "only peace opens the haul road")
	ok(not bool(_do(angry, "hold_warden", "ride:haul")["ok"]), "nobody rides a road that is shut")
	for ends in [["underground", "hold_warden", "deep", "still_speaker"], ["deep", "still_speaker", "underground", "hold_warden"]]:
		var s := _beside(d, ends[0], "folk", ends[1])
		var g := d.heir.gold
		var r := _do(d, ends[1], "ride:haul")
		ok(bool(r["ok"]) and str(r["go"]) == ends[3] and d.heir.gold < g, "%s sends the heir down the road" % ends[1])
		T.ride_to(s, str(r["go"]))
		ok(U.band(s) == ends[2] and Vector2(s.heir - L.spot(d.seed_value, ends[2], "folk", ends[3])["at"]).length() < 1.5, "and they step off beside %s" % ends[3])
		s.step(1)
		ok(s.space == L.space_of(ends[2]), "and are there")
	d.heir.gold = 0
	ok(not bool(_do(d, "hold_warden", "ride:haul")["ok"]), "it is not free")


func test_trade() -> void:
	var d := _fresh(11)
	var own := T.wares(d, "still_trader")
	ok(own.size() == (T._wares() as Array).size(), "the glass trader sells all of it")
	ok(T.wares(d, "hold_trader").is_empty(), "Karak Ostrum has none while the holds do not trade")
	for i in own.size():
		var g := d.heir.gold
		ok(bool(_do(d, "still_trader", "ware:%d" % i)["ok"]) and d.heir.gold == g - T.ware_price(d, i), "%s" % own[i]["label"])
	ok("still_lamp" in d.heir.inventory and "ley_glass_pendant" in d.heir.inventory, "and it is the heir's")
	for w in T._wares():
		if w.has("item"):   # (an item no shop keeps, that Karak Ostrum has not either)
			ok(str(GameItems.item_def(str(w["item"])).get("shop", "x")) == "" and GameFrontier.data()["hold"]["wares"].all(func(k): return str(k.get("item", "")) != str(w["item"])), "%s is sold nowhere else" % w["item"])
	_done(d, "lamp_glass", "end")
	_done(d, "letter_home", "stay")
	ok(T.wares(d, "hold_trader").size() == 2, "once they trade, Dagni has some of the glass")
	var dear := T.ware_price(_fresh(11), 0)
	_done(d, "long_quarrel", "peace")
	_done(d, "quiet_places", "end")
	ok(T.ware_price(d, 0) < dear, "and a friend of Stillglass pays less: %d, not %d" % [T.ware_price(d, 0), dear])
	# nobody gets rich by carrying a thing up, or down
	var h: Dictionary = U.data()["trade"]["hold"]
	for i in T._wares().size():
		var w: Dictionary = T._wares()[i]
		if w.has("material"):
			var up := GameShops.best_material_price(d, str(w["material"])) * int(w["qty"])
			ok(T.ware_price(d, i) >= up, "%s bought there is not sold above for more: %d, %d" % [w["material"], T.ware_price(d, i), up])
		else:
			ok(T.ware_price(d, i) >= GameItems.sell_price(d, str(w["item"])), "%s bought there is not sold above for more" % w["item"])
	for m in h["buys"]:
		GameCraft.add_material(d, m, 5 - GameCraft.have(d, m))
		var down := T.sell_price(d, m)
		var cost := int(floor(GameShops.unit_price(m) * 5.0 * GameData.enemy_scale(d.gen)))
		ok(down <= cost * 1.35, "%s carried down pays no more than the walk: bought for %d, sold for %d" % [m, cost, down])
		var g := d.heir.gold
		ok(bool(_do(d, "still_trader", "swap:" + m)["ok"]) and d.heir.gold == g + down and GameCraft.have(d, m) == 0, "it buys %s" % m)
		for k in GameFrontier.data()["hold"]["wares"]:
			if str(k.get("material", "")) == m:
				var dag := GameFrontier.ware_price(d, (GameFrontier.data()["hold"]["wares"] as Array).find(k))
				ok(down * float(k["qty"]) / 5.0 <= dag, "%s of Karak Ostrum is not worth more next door: %d for %d, %d for 5" % [m, dag, k["qty"], down])


func test_glass_and_lamp() -> void:
	var d := _fresh(12)
	var s := _beside(d, "deep", "thing", "listening_glass")
	ok(T.met(d), "walking into the hall opens it")
	ok(U.hint(s) == U.text("hint_glass"), "the glass has its hint")
	var before := str(s.use()["text"])
	_done(d, "quiet_places", "end")
	var after := str(s.use()["text"])
	ok(before != after and after.length() > before.length(), "with its ears out it tells of the Deep: %s" % after)
	var posts: Array = L.layout(d.seed_value, "deep")["spots"].filter(func(p): return str(p["kind"]) == "post")
	for p in posts:
		d.under["marks"] = d.under.get("marks", {})
		d.under["marks"][U.mark_key("k", "deep", str(p["key"]))] = d.world.year
	ok(str(s.use()["text"]).contains(U.text("glass_none")), "and knows when nothing is left")
	ok(GameFieldSpells.light_tiles(d) == 0.0, "no lamp, no more light")
	d.give_item("still_lamp")
	ok(GameFieldSpells.light_tiles(d) == 2.0, "the Stillglass lamp reaches farther")


func test_old_save() -> void:
	var d := _fresh(13)
	d.under = {"at": {"band": "deep", "x": 40, "z": 40, "gen": 1, "place": "hearthmere", "ox": 0, "oz": 0}, "seen": {"deep": [0, 14, 129]}, "found": ["c:deep:0", "c:deep:11", "hold"]}
	var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(str(e.under["seen"]) == str(d.under["seen"]) and str(e.under["found"]) == str(d.under["found"]), "a house that was below before finds its map as it was")
	ok(not L.spot(13, "deep", "folk", "still_speaker").is_empty() and not T.met(e), "and the second hold is there to be found")
	ok(not _fresh(13).to_save().has("under"), "a house that never went below saves nothing of it")


func test_where_it_leads() -> void:
	var d := _fresh(14)
	ok(T.marks(d, "deep").is_empty() and T.hint(_beside(d, "deep", "way", "up")) == "", "no errand, no mark and no hint")
	_do(d, "still_smith", "take:letter_home")
	ok(T.marks(d, "underground")[0]["at"] == L.spot(14, "underground", "folk", "hold_smith")["at"], "the map rings who the letter is for")
	ok(T.marks(d, "deep")[0]["at"] == L.spot(14, "deep", "way", "up")["at"], "and in the other band the way there")
	var s := _beside(d, "deep", "way", "up")
	s.heir = Vector2i(L.layout(14, "deep")["caverns"][-1]["c"])
	U.arrive(s)
	s.denizens = []
	ok(T.hint(s).contains("Svala") and U.status_line(s).contains("Svala"), "the status line says so: %s" % U.status_line(s))


func test_replay() -> void:
	var ends: Array = []
	for i in 2:
		var d := _fresh(28)
		GameCraft.add_material(d, "iron_ore", 20)
		for c in [["still_smith", "take:letter_home"], ["hold_smith", "step:letter_home:home"], ["hold_smith", "step:letter_home"], ["still_smith", "step:letter_home"], ["still_trader", "ware:2"], ["still_trader", "swap:iron_ore"], ["still_keeper", "rest"]]:
			var r := GameReplay.apply(d, {"op": "under", "do": "folk", "who": c[0], "id": c[1]})
			ok(bool(r["ok"]), "the replay plays %s (%s)" % [str(c), r["error"]])
		ends.append(GameReplay.fingerprint(d))
		for id in ["step:letter_home", "step:nobody", "step:", "ride:x", "ware:99", "ware:x", "swap:gold", "take:long_quarrelx"]:
			ok(not bool(GameReplay.apply(d, {"op": "under", "do": "folk", "who": "still_speaker", "id": id})["ok"]), "%s is turned away" % id)
	ok(ends[0] == ends[1], "and ends the same way twice")


func test_validator() -> void:
	for how in [["errands", "letter_home", "steps", []], ["errands", "camp_lost", "endings", {"end": {"thanks": "x"}}], ["errands", "long_quarrel", "after_any", ["nobody"]], ["roads", "haul", "ending", "war"],
			["errands", "quiet_places", "steps", [{"kind": "go", "mark": "nowhere", "say": "x"}, {"kind": "speak", "who": "still_listener"}]], ["errands", "lamp_glass", "steps", [{"kind": "bring", "material": "moonbeam", "who": "nobody"}]]]:
		var was: Variant = U.data()[how[0]][how[1]][how[2]]
		U.data()[how[0]][how[1]][how[2]] = how[3]
		ok(not T.validate().is_empty(), "the check finds a broken %s %s" % [how[1], how[2]])
		U.data()[how[0]][how[1]][how[2]] = was
	ok(T.validate().is_empty(), "and nothing once it is whole")


## Gold and experience for a step, as the data has them (level 1, the first generation).
func print_pay() -> void:
	var sums := {"one step": [0.0, 0.0, 0], "several": [0.0, 0.0, 0]}
	for id in U.data()["errands"]:
		var e: Dictionary = F.errand(id)
		var ends: Array = e["endings"].keys() if e.has("steps") else ["end"]
		for way in ends:
			var end: Dictionary = e.get("endings", {}).get(way, {})
			var n: int = (e["steps"] as Array).filter(func(s): return str(s.get("if", way)) == way).size() if e.has("steps") else 1
			var g := float(end.get("gold", e["gold"]))
			var x := float(end.get("xp", e["xp"]))
			var row: Array = sums["several" if e.has("steps") else "one step"]
			row[0] += g
			row[1] += x
			row[2] += n
			print("  %s (%s): %d steps, %d gold and %d xp, %.0f and %.0f a step" % [id, way, n, g, x, g / n, x / n])
	for k in sums:
		print("  %s: %.0f gold and %.0f xp a step" % [k, sums[k][0] / sums[k][2], sums[k][1] / sums[k][2]])
	ok(sums["several"][0] / sums["several"][2] <= sums["one step"][0] / sums["one step"][2] and sums["several"][1] / sums["several"][2] <= sums["one step"][1] / sums["one step"][2], "a step of a long errand pays no more than an errand of one step")
