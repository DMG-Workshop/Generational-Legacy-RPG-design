## Who inherits (GameHeirship): claims, wishes and how sore the passed over are, what the heir can do about it, the dispute after a
## succession and its ends, the fights nobody dies of, the branches of the family, and the bounds that keep a house from being ruined by it.
## Run: godot --headless --path . -s res://tests/test_game_heirship.gd
extends SceneTree

const BloodlinePanel := preload("res://ui/play/bloodline_panel.gd")
const SuccessionScreen := preload("res://ui/play/succession_screen.gd")
const Drama := preload("res://core/game/game_family_drama.gd")
const H := preload("res://core/game/game_heirship.gd")
const TOWNS := ["hearthmere", "ironford", "brinehaven"]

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
	GameDynasty.save_path = "user://test_heirship.json"
	ok(H.validate().is_empty() and Drama.validate().is_empty(), "the data validates: %s" % str(H.validate()))
	test_gate()
	test_claims()
	test_heeding()
	test_pledges()
	test_contest()
	test_honour()
	test_matter()
	test_hints()
	test_happy()
	test_opens()
	test_old_save()
	test_council()
	test_share()
	test_town()
	test_duel()
	test_walks_out()
	test_raids()
	test_peace_and_return()
	test_children_are_safe()
	test_unanswered()
	test_save()
	test_damaged()
	test_replay()
	test_autopilot()
	test_bounds()
	test_checks()
	await test_panel()
	await test_choosing()
	print("heirship tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A house with two children of 30 (or `years`), and the bond between them set to `bond`.
func _family(years: int = 30, bond: int = 0, kids: int = 2) -> GameDynasty:
	for s in range(1, 300):
		var d := GameDynasty.new_game(s, "Tess", "warrior", "faetouched", "human")
		d.pending_event = {}
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		d.heir.gold = 5000
		d.found_family(0)
		Drama.begin(d)
		if d.state != "life" or d.heir.children.size() < kids:
			continue
		while d.heir.children.size() > kids:
			d.heir.children.pop_back()
		d.bloodline["drama"].erase("kids")
		Drama.note_children(d)
		_age(d, years)
		_bond(d, d.heir.children[0], d.heir.children[1], bond)
		return d
	return null


func _bond(d: GameDynasty, a: GameHeir, b: GameHeir, want: int) -> void:
	Drama._shift_bond(d, a, b, want - Drama.bond(d, a, b))


func _age(d: GameDynasty, n: int) -> void:
	d.world.year += float(n)
	d.heir.age += float(n)


func _towns(d: GameDynasty, n: int) -> void:
	for id in TOWNS.slice(0, n):
		var t := GameKingdom.town(d, id)
		GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": id, "kind": "town", "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "since": 1, "paid": 3000,
			"homes": GameKingdom.homes_of(t), "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}])
	d.kingdom_gen = GameKingdom.CURRENT


func _said(d: GameDynasty) -> String:
	return "\n".join(d.journal.map(func(j): return str(j)))


func _reload(d: GameDynasty) -> GameDynasty:
	return GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))


## The first child was named heir, is bitter, and the second is chosen: a dispute is open. The new heir's gold is 1000.
func _disputed(years: int = 30, towns: int = 0, bond: int = -80) -> GameDynasty:
	var d := _family(years, bond)
	_towns(d, towns)
	if years >= 18:
		Drama.name_heir(d, d.heir.children[0])
	else:
		d.bloodline["drama"]["favour"] = {"id": d.heir.children[0].id, "year": 1}
	d._die("old age")
	GameGrudges.note_passed_over(d, 1)
	GameKin.note_siblings(d, 1)
	d.choose_heir(1)
	d.pending_event = {}
	d.heir.gold = 1000
	d.heir.age = 20.0   # (a new heir may be 16, and may not duel before they are 18: test_duel asks)
	return d


## The dispute as it is, made as bitter as `sore` and as likely to be found for the heir as `gap`.
func _bitter(d: GameDynasty, sore: int, gap: int = 0) -> void:
	H.dispute(d)["sore"] = sore
	H.dispute(d)["gap"] = gap


func test_gate() -> void:
	var d := GameDynasty.new_game(4, "Tess", "warrior", "faetouched", "human")
	var before := JSON.stringify(d.to_save())
	H.autopilot(d)
	ok(H.bot_pick(d) == 0 and not H.command(d, "council")["ok"] and not H.command(d, "talk", 1)["ok"] and not H.command(d, "begin")["ok"], "a house without family drama has none of it")
	ok(JSON.stringify(d.to_save()) == before and H.question(d).is_empty() and H.foretell(d, 0).is_empty(), "and is not changed by being asked")
	var plain := GameDynasty.new_game(9, "Bot", "warrior", "faetouched", "human")
	for i in 3:
		GameBot.live_life(plain)
		if plain.state != "succession":
			break
		GameBot.choose_best(plain)
	ok(not Drama.on(plain), "the autopilot does not begin it")


func test_claims() -> void:
	var d := _family()
	var a: GameHeir = d.heir.children[0]
	var b: GameHeir = d.heir.children[1]
	var rng := d.rng.state
	ok(H.claim(d, a) > 0 and H.claim(d, a) <= 100 and H.wish(d, a) == H.wish(d, a), "a claim is a figure of the child, and a wish does not change")
	var was := H.claim(d, b)
	b.life["mentored"] = 2
	ok(H.claim(d, b) > was, "what they were taught counts")
	was = H.claim(d, b)
	Drama.name_heir(d, b)
	ok(H.claim(d, b) == mini(100, was + int(H.setting("claim_named"))) and H.likely(d) == b, "being named counts for most")
	var sore := H.sore(d, a, b)
	_bond(d, a, b, 80)
	ok(H.sore(d, a, b) < sore, "one close to the heir minds less")
	_bond(d, a, b, -80)
	ok(H.sore(d, a, b) > sore or sore == 100, "a bitter one minds more")
	ok(H.sore(d, a, a) == 0 and d.rng.state == rng, "nobody minds themselves, and none of it draws the house's dice")
	ok(H.claim_line(d, a).contains(a.name) and not H.claim_line(d, a).contains("{"), "in words: %s" % H.claim_line(d, a))


func test_heeding() -> void:
	var d := _family(30, -40)
	var a: GameHeir = d.heir.children[0]
	var b: GameHeir = d.heir.children[1]
	Drama.name_heir(d, b)
	var was := H.sore(d, a, b)
	ok(H.claim_line(d, a).contains(H.text("wish_unknown")), "what they want is not known until they are asked")
	ok(H.command(d, "talk", a.id)["ok"] and H.sore(d, a, b) == was - int(H.setting("talk_heed")), "it helps to ask them")
	ok(not H.claim_line(d, a).contains(H.text("wish_unknown")) and not H.command(d, "talk", a.id)["ok"], "and is known then; not again at once")
	was = H.sore(d, a, b)
	var gold := d.heir.gold
	ok(H.command(d, "gift", a.id)["ok"] and d.heir.gold == gold - H.gift_cost(d) and H.sore(d, a, b) < was, "a gift costs gold and helps")
	ok(not H.command(d, "gift", a.id)["ok"], "two at once would be a bribe")
	_age(d, 3)
	d.heir.gold = 0
	ok(not H.command(d, "gift", a.id)["ok"] and H.command(d, "talk", a.id)["ok"], "a poor heir can still talk")
	for i in 40:
		H._heed(d, a.id, 50)
	ok(int(H.heed(d, a.id)["n"]) == int(H.setting("heed_max")), "nothing is heaped up for ever")


func test_pledges() -> void:
	var d := _family(30, -40)
	var a: GameHeir = d.heir.children[0]
	var b: GameHeir = d.heir.children[1]
	Drama.name_heir(d, b)
	var was := H.sore(d, a, b)
	ok(H.command(d, "pledge", a.id, "gold")["ok"] and H.sore(d, a, b) <= was - int(H.setting("sore_pledge")), "a promise of gold helps")
	ok(not H.command(d, "pledge", a.id, "post")["ok"], "one promise to each")
	ok(H.command(d, "unpledge", a.id)["ok"] and H.sore(d, a, b) == clampi(was - int(H.setting("broken_heed")), 0, 100), "a promise taken back is worse than none")
	ok(not H.command(d, "pledge", a.id, "town")["ok"] and not H.command(d, "pledge", a.id, "crown")["ok"], "a house without towns has none to give")
	_towns(d, 1)
	ok(H.spare_town(d).is_empty(), "the last town is never promised")
	_towns(d, 2)
	GameKingdom._put(d, "holdings", GameKingdom.holdings(d).slice(1))
	ok(H.command(d, "pledge", a.id, "town")["ok"] and str(H.pledge_of(d, a)["town"]) == "ironford", "one of two may be: %s" % str(H.pledge_of(d, a)))
	ok(H.command(d, "pledge", b.id, "post")["ok"] and H.has_post(d, b), "a post is given at once")
	d._die("old age")
	ok(GameKin.way(d, 1, a) == "kept", "one with the heir's word neither wanders off nor bears a grudge")
	d.choose_heir(1)
	ok(GameKingdom.holdings(d).size() == 1 and H.branches(d).size() == 1 and H.branches(d)[0]["town"]["id"] == "ironford" and str(H.branches(d)[0]["mood"]) == "warm", "the town goes with them, to a branch that is a friend")
	ok(H.dispute(d).is_empty() and not Drama._state(d).has("pledges") and not d.rivals.any(func(r): return r["name"] == a.full_name()), "and nothing is held against the house")
	var paid: Array = []
	for promised in [false, true]:
		d = _family(30, 0)
		if promised:
			H.pledge(d, d.heir.children[0], "gold")
		d._die("old age")
		var line := str(d.choose_heir(1))
		ok(line.contains("they were promised") == promised, "gold is paid when it was promised")
		paid.append(d.heir.gold)
	ok(paid[1] < paid[0] and paid[1] >= int(float(paid[0]) * (1.0 - H.setting("pledge_gold_share"))) - 1, "and it is that part of it and no more: %s" % str(paid))
	d = _family()
	H.pledge(d, d.heir.children[0], "gold")
	d._die("old age")
	d.choose_heir(0)
	ok(not Drama._state(d).has("pledges") and not _said(d).contains("they were promised"), "one who inherits needs no promise")
	d = _family()
	_towns(d, 2)
	H.pledge(d, d.heir.children[0], "town")
	GameKingdom._leave(d, str(H.pledge_of(d, d.heir.children[0])["town"]))
	was = H.sore(d, d.heir.children[1], d.heir.children[0])
	H.on_year(d, int(d.world.year), [])
	ok(H.pledge_of(d, d.heir.children[0]).is_empty() and int(H.heed(d, d.heir.children[0].id).get("n", 0)) == 0, "a town lost is a promise let go, and nobody's fault")


func test_contest() -> void:
	var seen := {}
	for y in 60:
		var d := _family(30 + y % 20, -30)
		d.world.year += float(y)
		var a: GameHeir = d.heir.children[0]
		var b: GameHeir = d.heir.children[1]
		Drama._state(d)["favour"] = {"id": b.id, "year": 1}
		var r := H.command(d, "contest", a.id)
		ok(r["ok"], "a contest is held: %s" % r["message"])
		var won := Drama.favoured(d) == a
		seen[won] = true
		ok(int(H.heed(d, a.id)["n"]) > 0 and int(H.heed(d, b.id)["n"]) > 0 and not H.command(d, "contest", a.id)["ok"], "both take it well, and it is not held again at once")
		if seen.size() > 1:
			break
	ok(seen.size() == 2, "either may win it")
	var young := _family(12)
	ok(not H.command(young, "contest", young.heir.children[0].id)["ok"], "children are not set against each other")


func test_honour() -> void:
	var d := _family()
	var a: GameHeir = d.heir.children[0]
	var gold := d.heir.gold
	ok(H.command(d, "honour", a.id)["ok"] and d.heir.gold == gold - H.honour_cost(d) and a not in Drama.at_home(d), "a grown child is sent out with honour")
	ok(H.branches(d).size() == 1 and H.branches(d)[0]["mood"] == "warm", "and founds a branch that is a friend")
	ok(not H.command(d, "honour", d.heir.children[1].id)["ok"], "the last one is kept for the house")
	var y := _family(15)
	ok(not H.command(y, "honour", y.heir.children[0].id)["ok"] and not H.command(y, "pledge", y.heir.children[0].id, "post")["ok"], "nobody under age is sent out or given a post")


func test_matter() -> void:
	for pick in ["portion", "steward", "contest", "not_now"]:
		var d := _family(30, -90)
		var a: GameHeir = d.heir.children[0]
		var b: GameHeir = d.heir.children[1]
		Drama._state(d)["favour"] = {"id": a.id, "year": 1}
		H._heed(d, b.id, -60)
		ok(Drama._possible(d).any(func(x): return x["m"]["id"] == "claim" and int(x["m"]["b"]) == b.id), "one who minds may come and ask")
		Drama._bring(d, {"id": "claim", "a": a.id, "b": b.id}, int(d.world.year))
		var was := H.sore(d, b, a)
		ok(Drama.answer(d, pick)["ok"], "%s can be answered" % pick)
		ok(H.sore(d, b, a) < was or pick == "contest" or pick == "not_now" and int(H.heed(d, b.id)["n"]) <= -60, "%s: and it bears on them" % pick)
	var calm := _family(30, 90)
	Drama.name_heir(calm, calm.heir.children[0])
	ok(not Drama._possible(calm).any(func(x): return x["m"]["id"] == "claim") or H.sorest(calm).size() > 0, "nobody content comes to ask")


func test_hints() -> void:
	var d := _family(30, -90)
	var a: GameHeir = d.heir.children[0]
	Drama._state(d)["favour"] = {"id": a.id, "year": 1}
	H._heed(d, d.heir.children[1].id, -40)
	var msgs: Array = []
	H.on_year(d, int(d.world.year), msgs)
	ok(msgs.size() == 1 and str(msgs[0]).contains(d.heir.children[1].name) and str(msgs[0]) in _said(d), "it shows in the Chronicle before it breaks: %s" % str(msgs))
	msgs = []
	H.on_year(d, int(d.world.year), msgs)
	ok(msgs.is_empty(), "and is said once")
	ok(GameFamilyHome.events(d).any(func(e): return e["key"] == "sore" and e["vals"]["child"] == d.heir.children[1].name), "and the family speaks of it at home")


func test_happy() -> void:
	for named in [0, 1]:
		var d := _family(30, 60)
		Drama.name_heir(d, d.heir.children[named])
		d._die("old age")
		ok(H.rival_for(d, named).is_empty() and H.foretell(d, named).size() == 1 and not H.foretell(d, named)[0]["bad"], "nobody would dispute the choice of the one named")
		var msgs := str(d.choose_heir(named))
		ok(H.dispute(d).is_empty() and H.branches(d).is_empty() and not msgs.contains("disput"), "a happy family passes on as it did")
		ok(not Drama._state(d).has("heed") and not Drama._state(d).has("dispute"), "and keeps nothing of it")


func test_opens() -> void:
	var d := _family(30, -80)
	var a: GameHeir = d.heir.children[0]
	Drama.name_heir(d, a)
	d._die("old age")
	var told := H.foretell(d, 1)
	ok(told.size() == 1 and told[0]["bad"] and str(told[0]["text"]).contains(a.name), "the choosing screen says who would dispute it: %s" % str(told))
	ok(GameKin.way(d, 1, a) == "disputes", "they neither leave nor stand by the house yet")
	GameGrudges.note_passed_over(d, 1)
	GameKin.note_siblings(d, 1)
	d.choose_heir(1)
	d.pending_event = {}
	var q := H.dispute(d)
	ok(q.get("name") == a.full_name() and not q["kid"] and d.state == "life" and _said(d).contains(H.text("dispute_opens", {"name": a.name, "heir": d.heir.name})), "it opens when the other is chosen")
	ok(not d.rivals.any(func(r): return r["name"] == a.full_name()) and GameCouncil.holds(d, "family_matter"), "it is no distant grudge, and the council speaks of it")
	var now := H.question(d)
	ok(now["choices"].map(func(c): return c["id"]) == ["council", "share", "duel", "go"], "what may be done: %s" % str(now["choices"].map(func(c): return c["id"])))
	ok(not JSON.stringify(now).contains("{\\") and not str(now["text"]).contains("{"), "and every word of it is filled in: %s" % now["text"])
	ok(H.question(_disputed(30, 3))["choices"].any(func(c): return c["id"] == "town"), "a house with towns may give one")


## A save from before these rules has no year they began: nothing is disputed in the first years after it is loaded.
func test_old_save() -> void:
	var d := _family(30, -80)
	Drama.name_heir(d, d.heir.children[0])
	var v: Dictionary = JSON.parse_string(JSON.stringify(d.to_save()))
	v["bloodline"]["drama"].erase("since")
	d = GameDynasty.from_dict(v)
	ok(Drama.on(d) and not Drama._state(d).has("since"), "an old save loads as it was")
	d._die("old age")
	ok(H.rival_for(d, 1).is_empty() and H.foretell(d, 1).is_empty(), "with no sudden quarrel")
	d.choose_heir(1)
	ok(H.dispute(d).is_empty(), "and none after it")
	H.on_year(d, int(d.world.year), [])
	ok(int(Drama._state(d)["since"]) == int(d.world.year), "the years are counted from then")


func test_council() -> void:
	var d := _disputed()
	var mine := 0
	for g in 60:
		d.gen = g + 2
		_bitter(d, 60, 100)
		if H._dice(d, ["council", d.gen, str(H.dispute(d)["name"])]).randf() < H.council_odds(d):
			mine += 1
	ok(mine > 30 and mine < 60, "a strong heir mostly wins a council, not always: %d of 60" % mine)
	_bitter(d, 100, -100)
	ok(is_equal_approx(H.council_odds(d), float(H.data()["settings"]["council_odds"][0])), "and a weak one always has some chance")
	var seen := {}
	for g in range(2, 80):
		d = _disputed() if d == null or H.dispute(d).is_empty() or H.dispute(d)["refused"] else d
		d.gen = g
		_bitter(d, 70, 0)
		var gold := d.heir.gold
		ok(H.command(d, "council")["ok"] and d.heir.gold == gold and d.state == "life", "a council costs nothing")
		var won := H.dispute(d).is_empty()
		seen[won] = true
		if not won:
			ok(H.dispute(d)["refused"] and not H.command(d, "council")["ok"] and H.command(d, "share")["ok"], "one that finds for the other asks for a share")
		if seen.size() > 1:
			break
	ok(seen.size() == 2, "it may go either way")


func test_share() -> void:
	var d := _disputed()
	var who := str(H.dispute(d)["name"])
	ok(H.command(d, "share")["ok"] and d.heir.gold == 1000 - int(1000.0 * H.setting("share_gold")), "a share is a part of the purse")
	ok(H.dispute(d).is_empty() and d.bloodline["kin"].any(func(k): return k["name"] == who and k["role"] == "helper"), "and they stand by the house")
	d = _disputed()
	d.heir.gold = 0
	ok(H.command(d, "share")["ok"] and d.heir.gold == 0, "a poor house settles too")


func test_town() -> void:
	var d := _disputed(30, 3)
	var gold := d.heir.gold
	ok(H.command(d, "town")["ok"] and GameKingdom.holdings(d).size() == 2 and d.heir.gold == gold and H.branches(d)[0]["mood"] == "warm", "a town settles it, and costs no gold")
	ok(not H.command(_disputed(30, 1), "town")["ok"], "the last town is not given")


func test_duel() -> void:
	for how in ["victory", "defeat", "fled"]:
		var d := _disputed()
		var who := str(H.dispute(d)["name"])
		var kills := JSON.stringify(d.heir.kills)
		var r := H.command(d, "duel")
		ok(r["ok"] and d.battle != null and d.battle.enemies.size() == 1 and d.battle.enemies[0]["name"] == who and d.battle.allies.is_empty(), "%s: the two of them meet alone" % how)
		ok(not H.command(d, "share")["ok"], "%s: and nothing else is done meanwhile" % how)
		if how == "victory":
			d = _reload(d)
			ok(d.battle != null and H.spares(d.battle), "a save in the middle of it still knows what it is")
			d.battle.enemies[0]["hp"] = 0
		elif how == "defeat":
			d.heir.hp = 0
		d.battle.result = how
		var extra := d.heir.extra_life_used
		d.finish_battle()
		ok(d.state == "life" and d.heir.hp >= 1 and d.heir.extra_life_used == extra and H.dispute(d).is_empty(), "%s: both live, and it is over" % how)
		ok(JSON.stringify(d.heir.kills) == kills and d.raise_offer.is_empty() and (d.loot.is_empty() or (d.loot["foes"] as Array).is_empty()), "%s: nobody was killed, searched or raised" % how)
		if how == "victory":
			ok(d.heir.gold == 1000 and d.bloodline["kin"].any(func(k): return k["name"] == who and k["role"] == "wanderer"), "won: they go to see the world")
		else:
			ok(d.heir.gold == 1000 - int(1000.0 * H.setting("leave_gold")) and H.branches(d)[0]["mood"] == "cold", "%s: they take their due and found a branch" % how)
	var young := _disputed()
	young.heir.age = 16.0
	ok(not H.command(young, "duel")["ok"] and H.command(young, "council")["ok"], "an heir under age is not let near a sword")
	var fought := 0
	for i in 6:   # played to the end by the autopilot's own tactics
		var d := _disputed()
		d.world.year += float(i)
		d.rng.seed = i
		H.command(d, "duel")
		GameBot.fight(d)
		ok(d.state == "life" and d.heir.hp >= 1 and H.dispute(d).is_empty(), "a duel fought out ends with both alive")
		fought += 1
	ok(fought == 6, "six of them")


func test_walks_out() -> void:
	var d := _disputed(30, 3)
	_bitter(d, 65)
	ok(H.command(d, "go")["ok"] and d.heir.gold == 1000 - int(1000.0 * H.setting("leave_gold")) and GameKingdom.holdings(d).size() == 3, "refused, they leave with part of the gold")
	ok(H.branches(d)[0]["mood"] == "cold", "and are strangers")
	d = _disputed(30, 3)
	_bitter(d, 95)
	H.command(d, "go")
	ok(H.branches(d)[0]["mood"] == "feud" and GameKingdom.holdings(d).size() == 2 and H.branches(d)[0].has("town"), "a bitter one takes a town, and it is a feud")
	d = _disputed(30, 1)
	_bitter(d, 95)
	H.command(d, "go")
	ok(GameKingdom.holdings(d).size() == 1 and not H.branches(d)[0].has("town"), "but never the last town")
	d = _disputed(30, 2)
	GameKingdom._put(d, "crown", {"name": "Northmark", "capital": "ironford", "law": "roads", "since": 1, "year": 1})
	ok(GameCrown.capital(d) == "ironford" and str(H.spare_town(d).get("id", "")) == "hearthmere", "and never the capital: %s" % str(H.spare_town(d).get("id", "")))


func _feud(gold: int = 1000) -> GameDynasty:
	var d := _disputed()
	_bitter(d, 95)
	H.command(d, "go")
	d.heir.gold = gold
	return d


func test_raids() -> void:
	var d := _feud()
	var b: Dictionary = H.branches(d)[0]
	var worst := 1000
	for i in 40:
		_age(d, 1)
		d.heir.age = 30.0
		H.on_year(d, int(d.world.year), [])
		if not H.branches(d).is_empty() and str(H.branches(d)[0]["mood"]) != "feud":
			break
	ok(b["mood"] == "cold" and int(b["raids"]) == int(H.setting("raid_max")) and d.state == "life", "left alone, the feud is over after %d raids" % int(b["raids"]))
	for i in int(H.setting("raid_max")):
		worst -= int(float(worst) * H.setting("raid_loss"))
	ok(d.heir.gold == worst and worst > 800, "and cost little: %d of 1000 left" % d.heir.gold)
	for how in ["victory", "defeat"]:
		d = _feud()
		b = H.branches(d)[0]
		b["raid"] = int(d.world.year) + 1
		b["raids"] = 1
		b["wins"] = int(H.setting("raid_wins")) - 1
		ok(H.command(d, "ride", 0)["ok"] and d.battle != null and d.battle.enemies.size() == int(H.setting("raid_swords")) and d.battle.enemies.all(func(e): return e["name"] == H.text("raid_foe")), "the heir rides out to meet hired swords, not kin")
		for e in d.battle.enemies:
			e["hp"] = 0 if how == "victory" else e["hp"]
		d.heir.hp = 0 if how == "defeat" else d.heir.hp
		d.battle.result = how
		d.finish_battle()
		ok(d.state == "life" and d.heir.hp >= 1 and not H.branches(d)[0].has("raid"), "%s: the raid is over and the heir lives" % how)
		ok((H.branches(d)[0]["mood"] == "cold") == (how == "victory"), "%s: enough raids beaten end the feud" % how)
	d = _feud()
	H.branches(d)[0]["raid"] = int(d.world.year) + 1
	ok(H.command(d, "walls", 0)["ok"] and d.heir.gold == 950 and not H.command(d, "walls", 0)["ok"], "or bars the gate, and loses a little")


func test_peace_and_return() -> void:
	var d := _disputed(30, 3)
	_bitter(d, 95)
	H.command(d, "go")
	var town := str(H.branches(d)[0]["town"]["id"])
	d.heir.gold = 0
	ok(not H.command(d, "peace", 0)["ok"], "peace costs gold")
	d.heir.gold = 5000
	var cost := H.peace_cost(d, H.branches(d)[0])
	ok(H.command(d, "peace", 0)["ok"] and d.heir.gold == 5000 - cost and H.branches(d)[0]["mood"] == "warm" and not H.command(d, "peace", 0)["ok"], "and is made once")
	var years := 0
	while not H.branches(d).is_empty() and years < 60:
		years += 1
		_age(d, 1)
		H.on_year(d, int(d.world.year), [])
	ok(H.branches(d).is_empty() and years >= int(H.setting("return_after")) and years < 60, "in time they come home (%d years)" % years)
	ok(GameKingdom.holds(d, town) and GameKingdom.holdings(d).size() == 3 and d.bloodline["kin"].any(func(k): return k["role"] == "returned"), "with the town they took")
	d = _feud()
	d.gen += int(H.setting("branch_gens"))
	H.on_year(d, int(d.world.year), [])
	ok(H.branches(d).is_empty(), "a branch nobody made peace with is a family of its own in time")


## Someone speaks for a child: they never fight, leave, are sent away or lose their home.
func test_children_are_safe() -> void:
	var d := _disputed(12)
	var q := H.dispute(d)
	ok(not q.is_empty() and q["kid"] and str(q["speaker"]) != "", "a child's part is asked for by a grown voice: %s" % str(q))
	if q.is_empty():
		return
	ok(H.question(d)["choices"].map(func(c): return c["id"]) == ["council", "share"], "and only words and gold answer it")
	for how in ["duel", "go", "town"]:
		ok(not H.command(d, how)["ok"] and d.battle == null and not H.dispute(d).is_empty(), "a child is never met with %s" % how)
	_age(d, 5)
	H.on_year(d, int(d.world.year), [])
	ok(H.dispute(d).is_empty() and H.branches(d).is_empty() and d.heir.gold >= 1000 - int(1000.0 * H.setting("share_gold")), "left waiting, the council settles it kindly")
	var babe := _family(5, -80)
	babe.bloodline["drama"]["favour"] = {"id": babe.heir.children[0].id, "year": 1}
	babe._die("old age")
	ok(H.rival_for(babe, 1).is_empty(), "nobody disputes anything for a small child")
	var lost := _family(30, -80)   # a damaged save has lost their birth
	Drama.name_heir(lost, lost.heir.children[0])
	lost.bloodline["drama"].erase("kids")
	lost._die("old age")
	ok(H.rival_for(lost, 1).is_empty(), "one whose age is not known counts as a babe")


func test_unanswered() -> void:
	var d := _disputed()
	_bitter(d, 65)
	H.on_year(d, int(d.world.year), [])
	ok(not H.dispute(d).is_empty(), "they wait for an answer")
	ok(int(H.dispute(d)["until"]) - int(d.world.year) >= Drama.ADULT - 16 + 1, "long enough for a young heir to come of age")
	_age(d, 6)
	var msgs: Array = []
	H.on_year(d, int(d.world.year), msgs)
	ok(H.dispute(d).is_empty() and H.branches(d).size() == 1 and not msgs.is_empty(), "and not for ever")
	d = _disputed()
	d.heir.children = []
	d._die("old age")
	ok(d.state == "succession" and d.candidates.size() > 0, "an heir who dies in the middle of it has an heir too")
	d.choose_heir(0)
	ok(d.state == "life" and H.dispute(d).is_empty() and H.branches(d)[0]["mood"] == "cold", "and the one who waited went their own way")


func test_save() -> void:
	var d := _family(30, -40)
	H.command(d, "talk", d.heir.children[0].id)
	H.command(d, "pledge", d.heir.children[1].id, "gold")
	for x in [d, _disputed(30, 3), _feud()]:
		var back := _reload(x)
		ok(_same(back, x), "it saves and loads whole")
	d = _disputed(30, 3)
	_bitter(d, 95)
	H.command(d, "go")
	H.branches(d)[0]["raid"] = 90
	ok(_same(_reload(d), d), "a branch with a town and a raid too")


func _same(a: GameDynasty, b: GameDynasty) -> bool:
	return JSON.stringify(a.to_save()["bloodline"], "", true) == JSON.stringify(b.to_save()["bloodline"], "", true)


func test_damaged() -> void:
	var d := _disputed(30, 3)
	_bitter(d, 95)
	H.command(d, "go")
	var q := H.dispute(_disputed()).duplicate(true)
	d.bloodline["drama"]["dispute"] = q
	d.bloodline["drama"]["heed"] = [{"id": 3, "n": 5}]
	d.bloodline["drama"]["pledges"] = [{"id": 3, "kind": "gold"}]
	for junk in [null, 7, "x", [], {}, [1, "a", {}], {"name": 4}, -1.0e30]:
		for key in ["since", "heed", "pledges", "dispute", "branches"]:
			var v: Dictionary = JSON.parse_string(JSON.stringify(d.to_save()))
			v["bloodline"]["drama"][key] = junk
			var back := GameDynasty.from_dict(v)
			ok(back != null and back.state == "life", "%s = %s loads" % [key, str(junk)])
			H.on_year(back, int(back.world.year), [])
			H.question(back)
			for b in H.branches(back):
				H.branch_line(back, b)
		for path in [["branches", "mood"], ["branches", "town"], ["branches", "race_id"], ["branches", "raid"], ["heed", "n"], ["pledges", "kind"]]:
			var v: Dictionary = JSON.parse_string(JSON.stringify(d.to_save()))
			v["bloodline"]["drama"][path[0]][0][path[1]] = junk
			var back := GameDynasty.from_dict(v)
			for b in H.branches(back):
				H.branch_line(back, b)
			ok(back.state == "life", "%s.%s = %s loads" % [path[0], path[1], str(junk)])
		for key in q:
			var v: Dictionary = JSON.parse_string(JSON.stringify(d.to_save()))
			v["bloodline"]["drama"]["dispute"][key] = junk
			var back := GameDynasty.from_dict(v)
			H.question(back)
			ok(back.state == "life", "dispute.%s = %s loads" % [key, str(junk)])


## The same commands on the same house come out the same, through the replay's own door.
func test_replay() -> void:
	var ends: Array = []
	for i in 2:
		var d := _disputed(30, 3)
		ok(GameReplay.apply(d, {"op": "kin", "do": "council"})["ok"], "a council is a command of a replay")
		if not H.dispute(d).is_empty():
			ok(GameReplay.apply(d, {"op": "kin", "do": "share"})["ok"], "and so is a share")
		ends.append(JSON.stringify(d.to_save()))
	ok(ends[0] == ends[1], "and they come out the same")
	var d := _family()
	for bad in [{"op": "kin"}, {"op": "kin", "do": 4}, {"op": "kin", "do": "murder"}, {"op": "kin", "do": "talk", "who": "x"}, {"op": "kin", "do": "talk", "who": 999999}, {"op": "kin", "do": "pledge", "who": d.heir.children[0].id, "what": 3}, {"op": "kin", "do": "peace", "who": 7}]:
		ok(not GameReplay.apply(d, bad)["ok"], "a damaged command is turned away: %s" % str(bad))
	ok(GameReplay.apply(d, {"op": "kin", "do": "talk", "who": d.heir.children[0].id})["ok"], "a sound one is done")


func test_autopilot() -> void:
	var d := _disputed()
	H.autopilot(d)
	ok(H.dispute(d).is_empty() and d.battle == null and d.heir.gold >= 1000 - int(1000.0 * H.setting("share_gold")), "the autopilot settles a dispute with words, then a share")
	d = _family(30, -70)
	Drama._state(d)["favour"] = {"id": d.heir.children[1].id, "year": 1}
	var was := H.sore(d, d.heir.children[0], d.heir.children[1])
	H.autopilot(d)
	ok(H.sorest(d).is_empty() and was < int(H.setting("sore_uneasy")) or H.sore(d, d.heir.children[0], d.heir.children[1]) < was, "and looks after those who mind")
	d._die("old age")
	ok(H.bot_pick(d) == 1, "and chooses the one named")


## Whatever happens, a house keeps its home, most of its purse and an heir to play.
func test_bounds() -> void:
	var home := {}
	for i in 12:
		var d := _disputed(30, 2)
		home = d.house.duplicate(true)
		_bitter(d, 100, -100)
		d.world.year += float(i)
		H.command(d, ["go", "duel"][i % 2])
		if d.battle != null:
			d.heir.hp = 0
			d.battle.result = "defeat"
			d.finish_battle()
			d.pending_event = {}
		for y in 30:
			d.world.year += 1.0
			H.on_year(d, int(d.world.year), [])
		ok(d.state == "life" and d.heir.gold >= 600 and d.house == home and GameKingdom.holdings(d).size() >= 1, "the worst of it leaves the house standing: %d gold" % d.heir.gold)


func test_checks() -> void:
	for bad in [["leave_gold", 0.9], ["raid_loss", 0.5], ["raid_max", 40], ["sore_sore", 99], ["council_odds", [0.0, 1.0]], ["duel_hurt", 0], ["gift_gold", "x"], ["claim_age", []], ["dispute_years", 0]]:
		H.data()["settings"][bad[0]] = bad[1]
		ok(not H.validate().is_empty(), "the check finds %s" % str(bad))
		H._cache = {}
	H.data()["wishes"][0]["pledge"] = "moon"
	ok(not H.validate().is_empty(), "and a wish nobody can grant")
	H._cache = {}
	Drama.data()["matters"][0]["choices"][0]["effects"]["pledge"] = "gold"
	ok(not Drama.validate().is_empty(), "and a promise in a matter that is not about who inherits")
	Drama._cache = {}


func _words(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).map(func(l): return (l as Label).text))


func _press(p: Control, name: String) -> void:
	var b: Button = p.find_child(name, true, false)
	ok(b != null and not b.disabled, "%s can be pressed" % name)
	if b != null and not b.disabled:
		b.pressed.emit()
	await process_frame


func _open(d: GameDynasty) -> Control:
	var p: Control = BloodlinePanel.new()
	p.dynasty = d
	root.add_child(p)
	await process_frame
	return p


func test_panel() -> void:
	var d := _family(30, -40)
	var kid: GameHeir = d.heir.children[0]
	var p: Control = await _open(d)
	ok(_words(p).contains(H.text("heading")) and p.find_child("Talk", true, false) == null, "the panel says who may inherit, and keeps what can be done folded")
	await _press(p, "Deal_%d" % kid.id)
	await _press(p, "Talk")
	await _press(p, "Gift")
	await _press(p, "Pledge_gold")
	await _press(p, "Unpledge")
	ok(int(H.heed(d, kid.id)["n"]) != 0 and H.pledge_of(d, kid).is_empty(), "what is pressed is done")
	await _press(p, "Contest")
	await _press(p, "Honour") if Drama._may_leave(d, kid) else null
	var ok_all := true
	for b in p.find_child("BloodlineScroll", true, false).find_children("*", "Button", true, false):
		ok_all = ok_all and (b as Button).focus_mode == Control.FOCUS_ALL and (b as Button).custom_minimum_size.y >= 44.0
	ok(ok_all, "every button can be reached by keys and pad, and is big enough for a finger")
	p.queue_free()
	d = _disputed(30, 3)
	p = await _open(d)
	ok(_words(p).contains(H.text("dispute_heading")), "a dispute is at the top of it")
	await _press(p, "Dispute_duel")
	ok(d.battle != null and (not is_instance_valid(p) or p.is_queued_for_deletion()), "a duel closes the panel, for the fight has the screen")
	await process_frame
	d = _feud()
	H.branches(d)[0]["raid"] = int(d.world.year) + 1
	d.heir.gold = 5000
	p = await _open(d)
	await _press(p, "Walls_0")
	await _press(p, "Peace_0")
	ok(H.branches(d)[0]["mood"] == "warm" and p.find_child("Peace_0", true, false) == null, "a branch is answered and made peace with from it")
	p.queue_free()
	await process_frame


class FakeApp extends Control:
	var dynasty: GameDynasty
	func autosave() -> void:
		pass
	func show_state() -> void:
		pass


func test_choosing() -> void:
	var d := _family(30, -80)
	Drama.name_heir(d, d.heir.children[0])
	d._die("old age")
	var app := FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	var s: Control = SuccessionScreen.new()
	s.app = app
	app.add_child(s)
	await process_frame
	ok(s.find_children("Disputed", "Label", true, false).size() == 1 and s.find_children("Undisputed", "Label", true, false).size() == 1, "each card says whether it would be disputed")
	s._finish(1, true)
	ok(d.state == "life" and not H.dispute(d).is_empty(), "and it is")
	app.queue_free()
	await process_frame
