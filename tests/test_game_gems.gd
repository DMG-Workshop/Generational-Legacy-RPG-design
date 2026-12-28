## Gems set in gear (GameGems, data/items/gems.json): the data and ways to break it; every kind and grade is an item of its own and helps in its
## own way; what a piece holds; setting, taking out, cutting and joining, with every refusal; what they do in a fight (to hit, skills, damage);
## the gems of gear that is sold, dropped, enchanted, stolen or passed on; finding them on dice of their own; saves, damaged saves, replays; and the
## shop panel's rows. Run: godot --headless --path . -s res://tests/test_game_gems.gd
extends SceneTree

const ItemIcon := preload("res://ui/play/item_icon.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")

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
	test_items()
	test_sockets()
	test_setting()
	test_same_kind()
	test_cutting()
	test_no_profit()
	test_fight()
	test_parting()
	test_finding()
	test_saves()
	test_replay()
	await test_panel()
	print("gem tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(town: String = "ironford", sd: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(sd, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world.location = town
	d.heir.gold = 1000000
	return d


## A dynasty at an hour the gem shops are open.
func _open(town: String = "ironford", sd: int = 7) -> GameDynasty:
	var d := _dyn(town, sd)
	var shop := "gem_cutter" if town == "ironford" else "jeweller"
	for i in 200:
		if GameShops.is_open(d, shop):
			break
		d.world_seconds += 20.0
	ok(GameShops.is_open(d, shop), "%s is open" % shop)
	return d


func _wear(d: GameDynasty, id: String) -> void:
	d.heir.inventory.append(id)
	GameItems._wear(d.heir, id)


func test_data() -> void:
	ok(GameGems.validate().is_empty(), "the data is sound: %s" % str(GameGems.validate()))
	var good := GameGems.data().duplicate(true)
	var breaks: Array = [
		func(x): x["settings"].erase("cut_share"), func(x): x["settings"]["same_kind"] = [1.0, 1.5], func(x): x["settings"]["sockets"].erase("armor"),
		func(x): x["grades"][2]["power"] = 0.1, func(x): x["grades"][0]["rarity"] = "nope", func(x): x["kinds"][0]["material"] = "cheese",
		func(x): x["kinds"][1]["main"]["stat"] = "nonsense", func(x): x["kinds"][1]["main"]["stat"] = "accuracy", func(x): x["kinds"].pop_back(), func(x): x["text"].erase("found")]
	for i in breaks.size():
		var bad: Dictionary = good.duplicate(true)
		breaks[i].call(bad)
		GameGems._cache = bad
		ok(not GameGems.validate().is_empty(), "break %d is found" % i)
	GameGems._cache = good
	GameGems._built.clear()


func test_items() -> void:
	var names := {}
	var says := {}
	for k in GameGems.data()["kinds"]:
		var last := 0.0
		var dear := 0
		for g in range(1, GameGems.top_grade() + 1):
			var id := GameGems.make_id(str(k["material"]), g)
			var def := GameItems.item_def(id)
			ok(GameGems.parse(id) == {"material": str(k["material"]), "grade": g}, "%s reads back" % id)
			ok(str(def.get("kind", "")) == "gem" and GameItems.slot_of(id) == "" and str(def["material"]) == str(k["material"]), "%s is a gem" % id)
			var e := GameGems.effects(id)
			ok(e[0]["value"] > last and int(def["price"]) > dear, "%s gives more and costs more than the last grade" % id)
			ok(e.size() == (2 if g >= 4 else 1), "%s gives %d things" % [id, e.size()])
			last = e[0]["value"]
			dear = int(def["price"])
			names[GameItems.item_name(id)] = true
			says[GameItems.describe(id)] = true
	ok(names.size() == 45 and says.size() == 45, "45 gems, no two alike (%d names, %d effects)" % [names.size(), says.size()])
	var colors := {}
	for k in GameGems.data()["kinds"]:
		colors[ItemIcon.color_of(GameGems.make_id(str(k["material"]), 5))] = true
	ok(colors.size() == 9, "each kind has a colour of its own")
	ok(GameGems.make_id("ruby", 2) == "cut_ruby", "the plain cut is the old item")
	for bad in ["gem:", "gem:ruby", "gem:ruby:0", "gem:ruby:6", "gem:ruby:2", "gem:cheese:3", "gem:ruby:x", "iron_sword"]:
		ok(not GameGems.is_gem(bad), "'%s' is no gem" % bad)
		ok(bad == "iron_sword" or GameItems.item_def(bad).is_empty(), "and no item")


func test_sockets() -> void:
	ok(GameGems.sockets("iron_sword") == 1 and GameGems.sockets("cut_ruby") == 0 and GameGems.sockets("") == 0 and GameGems.sockets("nothing") == 0, "gear holds gems, nothing else does")
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 300:
		var id := GameLoot.roll_item(r, 400, 50.0)
		ok(GameGems.sockets(id) >= 1 and GameGems.sockets(id) <= 4, "%s holds 1 to 4" % id)


func test_setting() -> void:
	var d := _dyn("hearthmere")
	var h := d.heir
	_wear(d, "iron_sword")
	var fine := GameGems.make_id("emerald", 3)
	ok(not GameGems.set_gem(d, "forge", "iron_sword", fine)["ok"], "a gem that is not carried is not set")
	h.inventory.append_array([fine, "cut_garnet"])
	h.hp = h.max_hp()
	var hp0 := h.max_hp()
	var gold := h.gold
	ok(GameGems.why_not_set(d, "bakery", "iron_sword", fine) != "" and GameGems.why_not_set(d, "gem_cutter", "iron_sword", fine) != "", "no baker does it, nor a shop that is not here")
	ok(GameGems.why_not_set(d, "forge", "cut_garnet", fine) != "" and GameGems.why_not_set(d, "forge", "iron_sword", "iron_sword") != "", "a gem takes no gem and a sword is none")
	var res := GameGems.set_gem(d, "forge", "iron_sword", fine)
	ok(res["ok"] and h.gems == {"iron_sword": [fine]} and fine not in h.inventory and h.gold < gold, "a smith sets it: %s" % res["text"])
	ok(h.max_hp() > hp0 and h.hp == h.max_hp(), "it helps at once, and a whole heir stays whole")
	ok(is_equal_approx(h.trait_total("max_hp") - GameGems.bonus(h, "max_hp"), h.trait_total("max_hp") - 0.08), "by what it says (%.3f)" % GameGems.bonus(h, "max_hp"))
	ok(GameGems.why_not_set(d, "forge", "iron_sword", "cut_garnet") == GameGems.text("full", {"item": "Iron Sword"}), "a full piece takes no more")
	ok(GameInventory.tooltip(d, "iron_sword").contains("Fine Emerald"), "the tooltip tells")
	GameItems.unequip(d, "weapon")
	ok(GameGems.bonus(h, "max_hp") == 0.0 and h.gems.has("iron_sword") and h.max_hp() == hp0, "in the pack it does nothing and stays set")
	ok(not GameInventory.is_junk(d, "iron_sword"), "gear with a gem is no junk")
	GameItems.equip(d, "iron_sword")
	ok(GameGems.take_out(d, "forge", "iron_sword", "cut_garnet")["ok"] == false, "what is not in it is not taken out")
	ok(GameGems.take_out(d, "forge", "iron_sword", fine)["ok"] and h.gems.is_empty() and fine in h.inventory and h.max_hp() == hp0, "it comes out whole")
	h.gold = 0
	ok(GameGems.why_not_set(d, "forge", "iron_sword", fine).contains("gold"), "it costs gold")


func test_same_kind() -> void:
	var d := _dyn()
	var h := d.heir
	_wear(d, "iron_sword")
	h.equipment["armor"] = "chain_mail" if not GameItems.item_def("chain_mail").is_empty() else ""
	h.equipment["trinket"] = GameLoot.make_id("common", "trinket", "ring", "gold" if GameMaterials.has("gold") else "silver", [], "", 0, 5)
	var a := GameGems.make_id("ruby", 5)
	h.gems = {"iron_sword": ["cut_ruby"], h.equipment["trinket"]: [a]}
	var big: float = GameGems.effects(a)[0]["value"]
	var small: float = GameGems.effects("cut_ruby")[0]["value"]
	ok(is_equal_approx(GameGems.bonus(h, "element_power"), big + small * 0.6), "the best of a kind is whole, the next less")
	h.gems["iron_sword"] = ["cut_topaz"]
	ok(is_equal_approx(GameGems.bonus(h, "element_power"), big) and is_equal_approx(GameGems.bonus(h, "luck"), 0.02), "two kinds are both whole")


func test_cutting() -> void:
	var d := _open()
	var h := d.heir
	ok(GameGems.why_not_cut(d, "gem_cutter", "ruby") != "", "no stone, no cut")
	GameCraft.add_material(d, "ruby", 400)
	ok(GameGems.why_not_cut(d, "forge", "ruby") == GameGems.text("no_cutter"), "a smith does not cut")
	var rng := d.rng.state
	var got := {}
	for i in 400:
		var res := GameGems.cut(d, "gem_cutter", "ruby")
		var g := int(GameGems.parse(res["gem"])["grade"])
		got[g] = int(got.get(g, 0)) + 1
	ok(d.rng.state == rng and GameCraft.have(d, "ruby") == 0 and int(d.stores["gems_cut"]) == 400, "400 stones cut on dice of their own")
	ok(got.size() == 5 and got[2] > got[3] and got[3] > got[4] and got[4] > got[5], "every grade comes, the better the rarer: %s" % str(got))
	ok(int(GameCraft.load_stores(d.stores)["gems_cut"]) == 400, "the count is saved, so a load cuts no other stone")
	h.inventory = ["cut_ruby", "cut_ruby"]
	ok(GameGems.why_not_combine(d, "gem_cutter", "cut_ruby") == GameGems.text("too_few", {"n": 3}), "two do not join")
	h.inventory.append("cut_ruby")
	ok(GameGems.combine(d, "gem_cutter", "cut_ruby")["ok"] and h.inventory == [GameGems.make_id("ruby", 3)], "three make one of the next grade")
	var top := GameGems.make_id("ruby", 5)
	h.inventory = [top, top, top]
	ok(GameGems.why_not_combine(d, "gem_cutter", top) == GameGems.text("best"), "nothing beats a perfect one")
	ok(GameGems.why_not_combine(_open("kingshold"), "jeweller", "cut_ruby") != GameGems.text("no_cutter"), "a jeweller does it too")


## Stones bought, cut or joined, and sold again must not make gold.
func test_no_profit() -> void:
	var d := _open()
	var rows: Array = GameGems.data()["grades"]
	for k in GameGems.data()["kinds"]:
		var m := str(k["material"])
		var worth := 0.0
		var all := 0.0
		for g in rows:
			worth += float(g["cut"]) * GameShops.best_price(d, GameGems.make_id(m, int(g["grade"])))
			all += float(g["cut"])
		ok(worth / all <= GameGems.cut_fee(d, m) + GameShops.unit_price(m), "%s: cutting to sell makes nothing (%.0f for %d)" % [m, worth / all, GameGems.cut_fee(d, m)])
		for g in range(1, 5):
			var id := GameGems.make_id(m, g)
			ok(GameShops.best_price(d, GameGems.next_id(id)) <= 3 * GameShops.best_price(d, id) + 3, "%s: nor does joining" % id)


func _fight(gem_kind: String, grade: int, foes: int = 1) -> GameBattle:
	var d := _dyn()
	_wear(d, "iron_sword")
	if gem_kind != "":
		d.heir.gems = {"iron_sword": [GameGems.make_id(gem_kind, grade)]}
	d.start_hunt("hunt")
	return d.battle


func test_fight() -> void:
	var plain := _fight("", 0)
	var ab := {"name": "Test", "stat": "str", "mult": 1.5, "type": "damage"}
	var base_hit: float = plain.expected_hits(-1, {}, 0)[0][1]
	var base_skill: float = plain.expected_hits(-1, ab, 0)[0][1]
	var g := _fight("garnet", 5)
	ok(g.expected_hits(-1, {}, 0)[0][1] > base_hit * 1.02, "a garnet: harder blows")
	var s := _fight("sapphire", 5)
	ok(is_equal_approx(s.expected_hits(-1, {}, 0)[0][1], base_hit) and s.expected_hits(-1, ab, 0)[0][1] > base_skill * 1.05, "a sapphire: harder skills, not harder blows")
	var q := _fight("quartz", 5)
	ok(is_equal_approx(float(q.unit_numbers(-1)["accuracy"]), 0.128) and q.expected_hits(-1, {}, 0)[0][1] > base_hit, "a quartz: more blows land")
	ok(float(plain.unit_numbers(-1)["accuracy"]) == 0.0 and float(plain.unit_numbers(-1)["skill"]) == 0.0, "none without")
	# played out: a nimble foe slips many plain blows and none of a sure hand's
	var missed := {}
	for kind in ["", "quartz"]:
		var b := _fight(kind, 5)
		b.enemies[0]["agi"] = 24
		var n := 0
		for i in 600:
			b.enemies[0]["hp"] = 100000
			if b._hit_enemy(0, 10.0, 1.0, 0.0, 0.0) < 0:
				n += 1
		missed[kind] = n
	ok(missed[""] > 40 and missed["quartz"] == 0, "played out: %s" % str(missed))
	# and the estimate is what is dealt
	var b := _fight("sapphire", 5)
	var want: float = b.expected_hits(-1, ab, 0)[0][1]
	var sum := 0.0
	for i in 1500:
		b.enemies[0]["hp"] = 100000
		b.enemies[0]["max_hp"] = 100000
		b.statuses.clear()
		b.resolve_ability(-1, ab, 0)
		sum += 100000 - int(b.enemies[0]["hp"])
	ok(absf(sum / 1500.0 - want) < want * 0.06, "a skill deals what it says (%.1f against %.1f)" % [sum / 1500.0, want])


func test_parting() -> void:
	var gem := GameGems.make_id("topaz", 4)
	for how in ["sell", "drop", "salvage", "lose", "shop"]:
		var d := _open()
		var h := d.heir
		h.inventory = ["iron_sword", "iron_sword"]
		h.gems = {"iron_sword": [gem]}
		var said := ""
		for i in 2:
			match how:
				"sell":
					said = GameItems.sell(d, "iron_sword")
				"drop":
					said = GameCarry.drop(d, "iron_sword")
				"salvage":
					said = GameCraft.salvage(d, "iron_sword")
				"lose":
					GameBags.lose(h, "iron_sword")
				"shop":
					said = GameShops.sell(d, "armourer", "iron_sword")
					if "iron_sword" in h.inventory:
						GameCarry.drop(d, "iron_sword")
			if i == 0:
				ok(h.gems.size() == 1 and gem not in h.inventory, "%s: with a copy left it stays set" % how)
		ok(h.gems.is_empty() and (gem in h.inventory) == (how != "lose"), "%s: then the gem %s" % [how, "is gone with it" if how == "lose" else "is back in the pack"])
		ok(how in ["lose", "shop"] or said.contains(GameGems.text("kept")), "%s: and it is told" % how)
	var d2 := _dyn()
	d2.heir.gems = {"iron_sword": [gem]}
	GameGems.prune(d2.heir)
	ok(d2.heir.gems.is_empty() and gem in d2.heir.inventory, "gear gone unseen leaves its gems")
	var old := GameLoot.make_id("common", "weapon", "sword", "iron", [], "", 0, 5)
	var new := GameLoot.make_id("legendary", "weapon", "sword", "iron", [], "", 0, 5)
	d2.heir.inventory = [new]
	d2.heir.gems = {old: [gem]}
	GameGems.rename(d2.heir, old, new)
	ok(gem in d2.heir.gems.get(new, []) or gem in d2.heir.inventory, "an enchanted piece keeps its gem")
	var d3 := _dyn()
	_wear(d3, "iron_sword")
	d3.heir.gems = {"iron_sword": [gem]}
	d3._die("old age")
	if d3.state == "succession":
		var parent := d3.heir
		d3.choose_heir(0)
		ok(d3.heir != parent and d3.heir.gems == {"iron_sword": [gem]}, "the next heir has it set")
		d3.heir.gems["iron_sword"].append("x")
		ok(parent.gems == {"iron_sword": [gem]}, "of their own")
	else:
		ok(false, "the line went on (%s)" % d3.state)


func test_finding() -> void:
	var n := 0
	var best := 0
	for sd in 300:
		var d := _dyn("ironford", sd)
		var rng := d.rng.state
		var before := d.heir.inventory.size()
		var lines := GameGems.after_search(d, [{}, {}])
		ok(lines.size() == d.heir.inventory.size() - before and d.rng.state == rng, "each find is told and draws no die of the house's") if lines.size() > 0 else null
		n += lines.size()
		for id in d.heir.inventory.slice(before):
			best = maxi(best, int(GameGems.parse(str(id))["grade"]))
	ok(n > 25 and n < 75, "about one foe in twelve carries one (%d of 600)" % n)
	ok(best < 5, "never a perfect one")
	for i in 30:
		var d := _dyn("ironford", i)
		GameGems.after_legend(d, "wolf")
		ok(int(GameGems.parse(str(d.heir.inventory.back()))["grade"]) >= 3, "a legend's is fine or better")
	ok(GameDrops.shape_of({"kind": "item", "item": "cut_ruby"}) == "gem", "on the ground it looks like one")


func test_saves() -> void:
	var d := _dyn()
	ok(not d.heir.to_dict().has("gems"), "a house with none saves nothing")
	_wear(d, "iron_sword")
	var gem := GameGems.make_id("diamond", 5)
	d.heir.gems = {"iron_sword": [gem]}
	d.heir.inventory.append(gem)
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.heir.gems == d.heir.gems and gem in back.heir.inventory and back.heir.defense() == d.heir.defense(), "saved and loaded alike")
	for bad in [null, 5, "x", [], {"iron_sword": 4}, {"iron_sword": ["cheese", 7]}, {"nothing": [gem]}, {"cut_ruby": [gem]}]:
		ok(GameGems.load_state(bad).is_empty(), "damaged gems load as none: %s" % str(bad))
	ok(GameGems.load_state({"iron_sword": [gem, gem, gem]}) == {"iron_sword": [gem]}, "never more than it holds")


func test_replay() -> void:
	var r := GameReplay.begin(7, "Tess", "warrior", "faetouched")
	r.dynasty.pending_event = {}
	ok(not r.do({"op": "gem", "work": "set", "shop": "forge", "gem": "cut_ruby", "item": "iron_sword"})["ok"], "a replay refuses what cannot be done")
	ok(not r.do({"op": "gem", "work": "eat", "shop": "forge", "gem": "cut_ruby"})["ok"] and not r.do({"op": "gem"})["ok"], "and nonsense")
	for x in [r.dynasty, null]:
		var d: GameDynasty = x if x != null else GameReplay.found(r.start)
		d.pending_event = {}
		d.heir.gold = 5000
		_wear(d, "iron_sword")
		d.heir.inventory.append("cut_ruby")
		ok(GameReplay.apply(d, {"op": "gem", "work": "set", "shop": "forge", "gem": "cut_ruby", "item": "iron_sword"})["ok"] and d.heir.gems.size() == 1, "and sets a gem")


func test_panel() -> void:
	var d := _open()
	_wear(d, "iron_sword")
	d.heir.inventory.append_array(["cut_ruby", "cut_ruby", "cut_ruby"])
	GameCraft.add_material(d, "garnet", 2)
	for shop in ["gem_cutter", "forge"]:
		var p: Control = ShopPanel.new()
		p.dynasty = d
		p.start_tab = shop
		root.add_child(p)
		await process_frame
		var names := p.find_children("Gem*", "Button", true, false).map(func(b): return str(b.name).rstrip("0123456789"))
		for want in ["GemPick", "GemSet"] + (["GemCut", "GemJoin"] if shop == "gem_cutter" else []):
			ok(want in names, "%s: the %s button (%s)" % [shop, want, names])
		ok(shop == "gem_cutter" or ("GemCut" not in names and "GemJoin" not in names), "a smith does not cut or join")
		if shop == "forge":
			(p.find_children("GemSet*", "Button", true, false)[0] as Button).pressed.emit()
			await process_frame
			ok(d.heir.gems == {"iron_sword": ["cut_ruby"]} and p.find_children("GemTake*", "Button", true, false).size() == 1, "pressed, the gem is set and can be taken out")
		p.queue_free()
		await process_frame
