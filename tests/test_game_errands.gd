## The errands of the notice boards (GameErrands, GameQuestRoad): parcels, travellers, materials and captives, in the text game and in the open world,
## with their time limits, their failures, a new heir, saves, the goal arrow, the pin and the board itself.
## Run: godot --headless --path . -s res://tests/test_game_errands.gd
extends SceneTree

const BoardPanel := preload("res://ui/play/board_panel.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const DIR := "user://test_errands/"
const ItemIcon := preload("res://ui/play/item_icon.gd")

var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	GameData.load_all()
	_types_on_every_board()
	_pay()
	_deliver()
	_escort_text()
	_escort_lost()
	_gather()
	_rescue_text()
	_time_runs_out()
	_an_heir_dies()
	_one_way_out()
	_saves()
	_far_boards()
	_autopilot()
	_ids()
	_escort_on_the_map()
	_escort_walked_from_the_map()
	_rescue_on_the_map()
	_sites()
	_goals()
	_ui.call_deferred()


func _ui() -> void:
	await process_frame
	await _board()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func fresh(gen: int = 2, place: String = "hearthmere", seed_val: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(seed_val, "Tester", "warrior", GameData.traits_in(["bloodline"])[0], "human")
	d.gen = gen
	d.heir.gen = gen
	d.heir.level = 30
	d.heir.lifespan = 100000.0
	d.heir.refresh_derived()
	d.heir.full_heal()
	d.world.visit(place)
	d.journal = []
	return d


## Turns the boards of a town until one posts an errand of a type, and takes it up: its id.
func take(d: GameDynasty, type: String, want: Callable = Callable()) -> String:
	for n in 400:
		for q in GameNotices.posted(d, d.world.location):
			if GameQuests.kind(q) == type and (not want.is_valid() or want.call(q)):
				d.quests.accept(d, str(q["id"]))
				ok(d.quests.is_active(str(q["id"])), "the %s notice is taken up" % type)
				return str(q["id"])
		d.world.year += float(GameNotices.setting("turn_years"))
	ok(false, "no %s notice was ever posted in %s" % [type, d.world.location])
	return ""


func end_fight(d: GameDynasty, result: String) -> Array:
	d.battle.result = result
	if result == "victory":
		for f in d.battle.enemies:
			f["hp"] = 0
	d.heir.hp = maxi(d.heir.hp, 1)
	return d.finish_battle()


func noisy(id: String) -> bool:
	return GameErrands.ambush_due({"id": id, "met": 0})


func _types_on_every_board() -> void:
	var d := fresh()
	for town in GameNotices.towns():
		var types := {}
		var wrong: Array = []
		for n in 1100:
			d.gen = 1 + n
			d.world.year = float(n) * 30.0
			var kinds: Array = []
			for id in GameNotices.ids(d, str(town)):
				var q := GameQuests.def(id)
				if q.is_empty():
					wrong.append(id)
					continue
				var kind := GameQuests.kind(q)
				kinds.append(kind)
				types[kind] = int(types.get(kind, 0)) + 1
				var words := "%s %s %s %s %s" % [q["name"], q["text"], q["outcome"], q["poster"], GameQuests.objective_text(q)]
				if "{" in words or "}" in words or "  " in words or str(q["name"]).length() > 42:
					wrong.append(q["name"])
			if kinds.size() != 3 or kinds[0] != "kill" or kinds[1] == kinds[2]:
				wrong.append(kinds)
		ok(wrong.is_empty(), "%s posts a bounty and two different errands every turn, all of them whole (not: %s)" % [town, wrong.slice(0, 3)])
		for type in GameErrands.KINDS:
			ok(int(types.get(type, 0)) > 300, "%s posts %s notices often: %s" % [town, type, types])


func _pay() -> void:
	var written: Array = GameData.quests.filter(func(q): return bool(q.get("repeatable", false)))
	var most: float = written.map(func(q): return float(q["reward"]["gold"])).max()
	var most_xp: float = written.map(func(q): return float(q["reward"]["xp"])).max()
	for gen in [1, 200, 500, 1100]:
		for town in GameNotices.towns():
			for type in ["deliver", "escort", "rescue"]:
				for to in (GameNotices.prisons(town) if type == "rescue" else GameNotices.towns().filter(func(t): return t != town)):
					var q := GameQuests.def("made:%s:%d:0:1:%s:%s:1" % [town, gen, type, to])
					ok(not q.is_empty() and float(q["reward"]["gold"]) <= most and float(q["reward"]["xp"]) <= most_xp * 1.1, "%s to %s in generation %d pays within what the bounties do: %s" % [type, to, gen, q.get("reward")])
	var d := fresh(1)
	for m in GameNotices.data()["materials"]:
		var shop := GameShops.unit_price(str(m["material"])) * float(m["count"]) * float(GameShops.setting("bundle_markup"))
		ok(float(m["gold"]) < shop, "%s is not worth buying in a shop to hand over (%d for %.0f)" % [m["material"], m["gold"], shop])
	ok(d.heir != null, "the pay was read")


func _deliver() -> void:
	var d := fresh()
	var id := take(d, "deliver", func(q): return q["objective"]["target"] == "ironford")
	var q := GameQuests.def(id)
	var item := str(q["objective"]["item"])
	ok(d.heir.inventory.count(item) == 1, "the parcel is in the pack")
	ok(GameBags.why_not_let_go(d.heir, item) != "", "and cannot be sold or left behind")
	ok("no " not in GameItems.item_name(item) and ItemIcon.glyph_of(item) == "parcel", "it has a name and a picture of its own")
	ok(GameQuests.pay_town(q) == "ironford", "the other town pays")
	d.travel("greenvale")
	ok(not d.quests.is_complete(d.quests.entry(id)), "a place on the way is not there yet")
	d.travel("ironford")
	ok(d.quests.is_complete(d.quests.entry(id)) and item not in d.heir.inventory, "in Ironford it is handed over")
	ok(d.journal.any(func(l): return "hands over" in str(l)), "and the journal says so")
	var gold := d.heir.gold
	d.quests.turn_in(d, id)
	ok(d.heir.gold - gold == GameQuests.reward_gold(d, q) and not d.quests.is_active(id), "and paid at its board")
	ok(d.quests.times_done("made.deliver") == 1, "and counted in the log")
	# Lost on the way.
	d = fresh()
	id = take(d, "deliver", func(w): return w["objective"]["target"] == "ironford")
	d.heir.inventory.erase(str(GameQuests.def(id)["objective"]["item"]))
	d.travel("greenvale")
	d.travel("ironford")
	ok(not d.quests.is_active(id) and d.journal.any(func(l): return "not in the pack" in str(l)), "without the parcel it has failed, and the journal says why")
	# Given up.
	d = fresh()
	id = take(d, "deliver")
	d.quests.abandon(d, id)
	ok(str(GameQuests.def(id)["objective"]["item"]) not in d.heir.inventory, "given up, the parcel goes back")
	ok(not d.quests.is_posted(d, GameQuests.def(id)), "and the notice is not put up again")


func _escort_text() -> void:
	var d := fresh()
	var id := take(d, "escort", func(q): return q["objective"]["target"] == "ironford" and noisy(q["id"]))
	var who := GameErrands.who_name(GameQuests.def(id))
	ok(who != "" and d.journal.any(func(l): return who + " falls in" in str(l)), "the traveller joins, by name")
	d.travel("greenvale")
	ok(d.battle != null and d.battle.enemies.size() == 2, "they are set on, on the road")
	var said := end_fight(d, "victory")
	ok(d.quests.is_active(id) and said.any(func(l): return who in str(l)), "beaten off, the traveller is told of: %s" % [said])
	d.pending_event = {}
	d.travel("ironford")
	ok(d.battle == null and d.quests.is_complete(d.quests.entry(id)), "the rest of the way is quiet, and they are home")
	d.pending_event = {}
	ok(d.quests.turn_in(d, id).size() > 0 and d.quests.times_done("made.escort") == 1, "Ironford pays")
	# Set on just before the gate: the fight comes before the welcome.
	d = fresh(2, "ironford")
	id = take(d, "escort", func(q): return q["objective"]["target"] == "brinehaven" and noisy(q["id"]))
	d.travel("brinehaven")
	ok(d.battle != null and not d.quests.is_complete(d.quests.entry(id)), "a road straight to the town has its fight first")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(back.quests.entry(id) == d.quests.entry(id), "saved in the middle of it, the escort is as it was")
	end_fight(d, "victory")
	ok(d.quests.is_complete(d.quests.entry(id)), "won, the traveller is in Brinehaven")
	# A road with no ambush.
	d = fresh(2, "ironford")
	id = take(d, "escort", func(q): return q["objective"]["target"] == "brinehaven" and not noisy(q["id"]))
	d.travel("brinehaven")
	ok(d.battle == null and d.quests.is_complete(d.quests.entry(id)), "some roads are quiet")


func _escort_lost() -> void:
	var d := fresh()
	var id := take(d, "escort", func(q): return q["objective"]["target"] == "kingshold" and noisy(q["id"]))
	d.travel("whisperwood")
	ok(d.battle != null, "the road is watched")
	var said := end_fight(d, "fled")
	ok(d.quests.is_active(id) and int(d.quests.entry(id)["nerve"]) == 1 and said.any(func(l): return "hurt" in str(l)), "fled from once, the traveller is hurt and says so")
	d.pending_event = {}
	d.travel("hollow_barrow")
	ok(d.battle != null, "and they are followed")
	said = end_fight(d, "fled")
	ok(not d.quests.is_active(id) and said.any(func(l): return "has failed" in str(l)), "fled from twice, they are lost: %s" % [said])
	ok(d.quests.times_done("made.escort") == 0 and not d.quests.is_posted(d, GameQuests.def(id)), "it counts as no success, and does not go up again")


func _gather() -> void:
	var d := fresh()
	var id := take(d, "gather")
	var o: Dictionary = GameQuests.def(id)["objective"]
	var m := str(o["material"])
	var n := int(o["count"])
	GameCraft.add_material(d, m, n - 1)
	var e := d.quests.entry(id)
	ok(int(e["progress"]) == n - 1 and not d.quests.is_complete(e), "what comes into the stores is counted")
	ok("not finished" in str(d.quests.turn_in(d, id)[0]).to_lower() or d.quests.is_active(id), "and one short is not enough")
	GameCraft.add_material(d, m, 3)
	ok(d.quests.is_complete(e) and d.journal.any(func(l): return str(GameQuests.def(id)["name"]) in str(l)), "enough of it is told")
	GameCraft.add_material(d, m, -3)
	ok(not d.quests.is_complete(e), "used for something else, it is short again")
	GameCraft.add_material(d, m, 3)
	d.quests.turn_in(d, id)
	ok(not d.quests.is_active(id) and GameCraft.have(d, m) == 2, "the board takes what it asked for and leaves the rest")
	var d2 := fresh()
	GameCraft.add_material(d2, "oak", 40)
	d2.world.visit("brinehaven")
	d2.quests.accept(d2, "nb_storm_masts")
	ok(d2.quests.is_complete(d2.quests.entry("nb_storm_masts")), "a house whose stores are full has it at once")
	d2.quests.turn_in(d2, "nb_storm_masts")
	ok(GameCraft.have(d2, "oak") == 26 and not d2.quests.is_posted(d2, GameQuests.def("nb_storm_masts")), "a written errand is done once an Age")


func _rescue_text() -> void:
	var d := fresh()
	var id := take(d, "rescue", func(q): return q["objective"]["target"] == "mirefen")
	d.start_hunt("hunt")
	end_fight(d, "victory")
	ok(not d.quests.is_complete(d.quests.entry(id)), "a fight won elsewhere frees no one")
	d.travel("mirefen")
	d.pending_event = {}
	ok(d.journal.any(func(l): return "is held near" in str(l)), "at the place, the journal says what to do")
	d.start_hunt("hunt")
	end_fight(d, "fled")
	ok(not d.quests.is_complete(d.quests.entry(id)), "a fight fled from neither")
	d.start_hunt("hunt")
	end_fight(d, "victory")
	ok(d.quests.is_complete(d.quests.entry(id)), "a fight won there does")
	d.travel("hearthmere")
	d.pending_event = {}
	d.quests.turn_in(d, id)
	ok(d.quests.times_done("made.rescue") == 1, "and the board that asked pays")


func _time_runs_out() -> void:
	for type in GameErrands.KINDS:
		var d := fresh()
		var id := take(d, type, func(q): return type != "gather" or GameCraft.have(d, str(q["objective"]["material"])) == 0)
		var e := d.quests.entry(id)
		ok(float(e["due"]) == d.world.year + float(GameQuests.def(id)["objective"]["years"]) and "years left" in GameErrands.time_line(d, e), "a %s errand has a time limit and says so" % type)
		d.world.year = float(e["due"]) - 0.5
		d.pass_time(0.25)
		ok(d.quests.is_active(id) and "Less than a year" in GameErrands.time_line(d, e), "until it is up it stands")
		var said: Array = d.pass_time(1.0)
		ok(not d.quests.is_active(id) and said.any(func(l): return "time for" in str(l)) and d.journal.any(func(l): return "time for" in str(l)), "then a %s errand has failed, and says so" % type)
		ok(not d.heir.inventory.any(func(i): return str(i).begins_with("parcel_")), "no parcel stays behind")
	var d := fresh()
	d.quests.accept(d, str(GameNotices.ids(d, "hearthmere")[0]))
	d.pass_time(60.0)
	ok(d.quests.active.size() == 1, "a bounty has no time limit, as before")
	d = fresh()
	d.quests.accept(d, "nb_fever_chest")
	d.pass_time(20.0)
	ok(d.quests.active.is_empty() and d.quests.record["nb_fever_chest"]["times"] == 0 and not d.quests.is_posted(d, GameQuests.def("nb_fever_chest")), "a written errand that failed is gone for this Age")
	ok(GameQuests.from_dict(JSON.parse_string(JSON.stringify(d.quests.to_dict()))).times_done("nb_fever_chest") == 0, "and is no success after a load")


func _next_heir(d: GameDynasty) -> void:
	d._die("slain in battle")
	d.choose_heir(0)


func _an_heir_dies() -> void:
	var d := fresh(2, "kingshold")
	var parcel := take(d, "deliver")
	var with := take(d, "escort", func(q): return noisy(q["id"]))
	var due := float(d.quests.entry(with)["due"])
	_next_heir(d)
	ok(d.quests.is_active(parcel) and str(GameQuests.def(parcel)["objective"]["item"]) in d.heir.inventory, "the parcel passes with the pack")
	var e := d.quests.entry(with)
	ok(float(e["due"]) == due + float(GameNotices.setting("grace_years")), "the next heir has a little longer")
	ok(e.has("waits") and GameErrands.escorts(d).is_empty(), "the traveller waits in the town they set out from")
	ok("waits in Kingshold" in GameErrands.state_line(GameQuests.def(with), e), "and the board says so")
	GameErrands.on_arrive(d, str(GameQuests.def(with)["objective"]["target"]))
	ok(not d.quests.is_complete(e), "the heir alone brings no one")
	GameErrands.on_arrive(d, "kingshold")
	ok(GameErrands.escorts(d).size() == 1, "met there, they go on together")
	d = fresh()
	with = take(d, "escort")
	_next_heir(d)
	ok(GameErrands.escorts(d).size() == 1, "in the house's own town they need not be fetched")


## Every quest leaves the log by GameQuests.close: no other line of the game takes one out.
func _one_way_out() -> void:
	var found: Array = []
	for f in DirAccess.get_files_at("res://core/game/"):
		if f.ends_with(".gd"):
			for line in FileAccess.get_file_as_string("res://core/game/" + f).split("\n"):
				if "active.erase(" in line and ("quests" in line or f == "game_quests.gd"):
					found.append(f)
	ok(found == ["game_quests.gd"], "one way out of the log: %s" % [found])


func _saves() -> void:
	var d := fresh()
	for type in ["escort", "rescue"]:
		take(d, type)
	d.quests.active[0]["nerve"] = 1
	d.quests.active[0]["waits"] = true
	var back := GameQuests.from_dict(JSON.parse_string(JSON.stringify(d.quests.to_dict())))
	ok(back.active == d.quests.active, "errands come back as they were: %s" % [back.active])
	var id := str(d.quests.active[0]["id"])
	var rough := GameQuests.from_dict({"active": [{"id": id, "due": "soon", "nerve": -5, "met": 99, "waits": 3, "road": "x"}]})
	ok(rough.active == [{"id": id, "progress": 0, "gen": 1, "by": "", "nerve": 1, "met": 2}], "a damaged one loads as what holds: %s" % [rough.active])
	var old := GameQuests.from_dict({"active": [{"id": "hm_wolf_cull", "progress": 2, "gen": 1, "by": "A", "due": 4.0}], "done": [], "record": {}})
	ok(old.active == [{"id": "hm_wolf_cull", "progress": 2, "gen": 1, "by": "A"}], "a hunt under way in an old save is as it was")


func _far_boards() -> void:
	var d := fresh()
	d.world.year = 0.0
	d.world.stand_in("ironford")
	var bad := 0
	for n in 60:
		var kinds: Array = d.quests.postings(d, d.world.location).map(func(q): return GameQuests.kind(q))
		if "kill" not in kinds or kinds.any(func(k): return k in ["deliver", "escort", "rescue"]):
			bad += 1
		d.world.year += 3.0
	ok(bad == 0, "a far town's board has its bounty, and nothing that leads along roads it has not")
	d.world.stand_out()


func _autopilot() -> void:
	var d := fresh(3)
	for town in GameNotices.towns():
		d.world.visit(town)
		GameQuests.bot_tick(d)
	ok(d.quests.active.all(func(e): return not GameErrands.is_errand(GameQuests.def(str(e["id"])))), "the autopilot takes no errand")


func _ids() -> void:
	for bad in ["made:hearthmere:1:0:1:deliver:hearthmere:1", "made:hearthmere:1:0:1:deliver:greenvale:1", "made:hearthmere:1:0:1:deliver:ironford:99", "made:hearthmere:1:0:1:escort:nowhere:1",
			"made:hearthmere:1:0:1:rescue:the_rift:1", "made:hearthmere:1:0:1:gather:oak:3", "made:hearthmere:1:0:1:gather:cheese:3"]:
		ok(GameQuests.def(bad).is_empty(), "'%s' is no quest" % bad)


# ---------------------------------------------------------------- the open world

func _put(sb: GameSandbox, t: Vector2i) -> void:
	sb.heir = t
	sb.creatures = []
	sb.rest_until = INF


func _escort_on_the_map() -> void:
	var d := fresh()
	d.heir.level = 60
	d.heir.refresh_derived()
	d.heir.full_heal()
	var id := take(d, "escort", func(q): return q["objective"]["target"] == "ironford" and noisy(q["id"]))
	var sb := GameSandbox.start(d)
	sb.rest_until = INF
	sb.step()
	ok(sb.travellers.size() == 1 and GameQuestRoad.people(sb, sb.heir_point().x, sb.heir_point().y, 20.0).size() == 1, "the traveller stands by the heir")
	for i in 40:
		var way := sb.can_step(1, 0)
		if way["ok"]:
			sb.move(1, 0)
		sb.step()
	var a: Dictionary = sb.travellers[0]
	ok(Vector2(a["x"], a["z"]).distance_to(sb.heir_point()) < 9.0, "and walks behind")
	var named := sb.name_at(float(a["x"]), float(a["z"]))
	ok(not named.is_empty(), "and can be clicked: %s" % [named])
	var from := GameTravel.anchor_tile("hearthmere")
	var to := GameTravel.anchor_tile("ironford")
	var e := d.quests.entry(id)
	ok(not GameQuestRoad.waits_at(d, e, sb.heir), "nothing waits by the gate")
	var t := Vector2i(Vector2(from).lerp(Vector2(to), 0.75))
	ok(GameQuestRoad.waits_at(d, e, t), "it waits further along")
	_put(sb, t)
	for i in 12:
		if d.battle == null:
			sb.creatures = []
			sb.step()
	ok(d.battle != null and str(sb.fight_site.get("quest", "")) == id, "there they are set on")
	end_fight(d, "victory")
	sb.after_fight()
	ok(int(e["met"]) == 1 and not e.has("road") and not GameQuestRoad.waits_at(d, e, t), "beaten off, the rest of the road is clear")
	_put(sb, to)
	sb._arrive()
	ok(d.quests.is_complete(e), "walking into Ironford brings them home")
	sb.step()
	ok(sb.travellers.is_empty(), "and they go their own way")


func _escort_walked_from_the_map() -> void:
	var d := fresh()
	var id := take(d, "escort", func(q): return q["objective"]["target"] == "ironford" and noisy(q["id"]))
	var sb := GameSandbox.start(d)
	var from := GameTravel.anchor_tile("hearthmere")
	var to := GameTravel.anchor_tile("ironford")
	var path: Array = []
	for i in 101:
		path.append(Vector2i(Vector2(from).lerp(Vector2(to), float(i) / 100.0)))
	var at := GameQuestRoad.on_path(d, path)
	ok(at > 25 and at < 95, "a walk from the map stops where the ambush waits (%d of 100)" % at)
	_put(sb, path[at])
	ok(GameQuestRoad.spring_here(sb) and d.battle != null, "and the fight is there")
	end_fight(d, "fled")
	sb.after_fight()
	ok(int(d.quests.entry(id)["nerve"]) == 1 and GameQuestRoad.on_path(d, path) > at, "fled from, a second waits further on")
	d.quests.active.clear()
	ok(GameQuestRoad.on_path(d, path) == -1, "with no one along, nothing waits")


func _rescue_on_the_map() -> void:
	for how in ["use", "site"]:
		var d := fresh()
		var id := take(d, "rescue", func(q): return q["objective"]["target"] == "greenvale")
		var sb := GameSandbox.start(d)
		var q := GameQuests.def(id)
		var s := GameQuestRoad.site(d, q)
		var t: Vector2i = s["tile"]
		_put(sb, t + Vector2i(1, 0))
		var seen := GameQuestRoad.people(sb, float(t.x), float(t.y), 10.0)
		ok(seen.size() == 1 and str(seen[0]["job_id"]) == "captive", "the captive is there to be seen")
		ok("Use: fight" in GameQuestRoad.hint(sb), "and the place line says what to do")
		if how == "use":
			sb.creatures = []
			var r := sb.use()
			ok(bool(r["ok"]) and d.battle != null, "Use starts the fight: %s" % [r])
			end_fight(d, "fled")
			sb.after_fight()
			ok(not d.quests.is_complete(d.quests.entry(id)), "fled from, they are still held")
			d.heir.full_heal()
			_put(sb, t + Vector2i(1, 0))
			sb.use()
			end_fight(d, "victory")
			sb.after_fight()
		else:
			ok(str(s["id"]) != "", "Greenvale has a landmark to hide someone at")
			GameQuestRoad.site_won(sb, GameWildsSites.get_landmark(d, str(s["id"])))
		ok(d.quests.is_complete(d.quests.entry(id)), "the captors beaten (%s), the captive is free" % how)
		ok(GameQuestRoad.people(sb, float(t.x), float(t.y), 10.0).is_empty() and GameQuestRoad.hint(sb) == "", "and gone home")


## A captive is always somewhere a heir can stand and walk to.
func _sites() -> void:
	for seed_val in [5, 77]:
		var d := fresh(2, "hearthmere", seed_val)
		GameSandbox.start(d)
		var ground := GamePath.world_ground(d)
		for l in GameData.world["locations"]:
			if str(l["type"]) == "town" or not GameNotices.towns().any(func(t): return str(l["id"]) in GameNotices.prisons(t)):
				continue
			var s := GameQuestRoad.site(d, {"objective": {"target": str(l["id"])}})
			var t: Vector2i = s["tile"]
			var free_by := 0
			for x in range(-2, 3):
				for z in range(-2, 3):
					if GamePath.passable(ground, Vector3i(t.x + x, GameBuild.SURFACE, t.y + z), GamePath.data()["movers"]["walker"]):
						free_by += 1
			ok(free_by >= 4, "%s: the captive at %s can be walked up to (%d free tiles, seed %d)" % [l["id"], t, free_by, seed_val])
			ok(Vector2(t).distance_to(Vector2(GameTravel.anchor_tile(str(l["id"])))) <= 170.0, "and is held near it")


func _goals() -> void:
	var d := fresh()
	var ids := {}
	for type in GameErrands.KINDS:
		ids[type] = take(d, type)
	var list := GameGoal.all(d, GameTravel.anchor_tile("hearthmere"))
	var of := func(gid: String) -> Array: return list.filter(func(g): return str(g["id"]) == gid)
	ok((of.call("quest_visit") as Array).size() == 2 and (of.call("quest_free") as Array).size() == 1 and (of.call("quest_gather") as Array).size() == 1, "every errand has its goal: %s" % [list.map(func(g): return g["label"])])
	ok(of.call("quest_free")[0]["tile"] == GameQuestRoad.site(d, GameQuests.def(ids["rescue"]))["tile"], "a rescue points at where they are held")
	ok(GameQuestRoad.pin(d, ids["rescue"]) != "" and GameTravel.pin_tile(d) == GameQuestRoad.site(d, GameQuests.def(ids["rescue"]))["tile"], "and is pinned there")
	ok(GameQuestRoad.pin(d, ids["deliver"]) != "" and GameTravel.pin_place(d) == GameQuests.pay_town(GameQuests.def(ids["deliver"])), "a parcel pins the town it is for")


func _find(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is Label or c is Button:
			out.append(c)
		_find(c, out)
	return out


## The board in the game's own window at three sizes of text and screen: everything is inside it, and what is longer scrolls.
func _board() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	var app := GameApp.new()
	root.add_child(app)
	for size in [[Vector2i(1280, 720), false, 1.0], [Vector2i(1280, 720), false, 2.0], [Vector2i(844, 390), true, 1.0], [Vector2i(844, 390), true, 2.0]]:
		UiSettings.force_mobile = 1 if size[1] else 0
		UiSettings.force_touch = 1 if size[1] else 0
		root.size = size[0]
		app.set_ui_scale(size[2])
		await process_frame
		app.new_game("Tess", "warrior", "faetouched", 77, "human")
		var d := app.dynasty
		d.gen = 2
		d.pending_event = {}
		for type in GameErrands.KINDS:
			take(d, type)
		app.show_state()
		await process_frame
		var where := "%dx%d at %d%%" % [size[0].x, size[0].y, int(float(size[2]) * 100.0)]
		var p: Control = BoardPanel.new()
		p.dynasty = d
		app.current.add_child(p)
		for i in 4:
			await process_frame
		var words: Array = _find(p, []).map(func(c): return str(c.text))
		ok(words.any(func(w): return " left: " in w) and words.count("Pin on map") == 3 and words.has("Errand"), "%s: the board shows an errand's time, its pin and its kind" % where)
		var room := Rect2(UiSettings.insets.position, UiSettings.room(app)).grow(1.0)
		var off: Array = _find(p, []).filter(func(c): return c.is_visible_in_tree() and c.size.x > 0.0 and (c.get_global_rect().end.x > room.end.x or c.get_global_rect().position.x < room.position.x))
		ok(off.is_empty(), "%s: nothing runs off the board: %s" % [where, off.map(func(c): return [c.text, c.get_global_rect()]).slice(0, 3)])
		var pins: Array = _find(p, []).filter(func(c): return c is Button and str(c.text) == "Pin on map")
		if size[1]:
			ok(pins.all(func(b): return b.size.y >= 32.0), "%s: its buttons can be hit with a finger" % where)
		if not pins.is_empty():
			pins[0].pressed.emit()
		ok(GameTravel.has_pin(d), "%s: the pin button pins" % where)
		for l in BoardPanel.summary_lines(d):
			ok("{" not in l and l.length() > 10, "the life screen's line reads: %s" % l)
		p.queue_free()
		await process_frame
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
