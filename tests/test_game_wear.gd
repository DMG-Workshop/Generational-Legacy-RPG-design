## Gear wear and repair (data/items/wear.json, GameWear): the data; what a fight wears and what it does not; the bonuses a badly worn piece
## gives; that nothing ever vanishes; mending at a town's forge and the family's own, what it costs and why it is refused; heirlooms, never
## turned away; a house from before the rules, whose gear stays as new; saves (sound, damaged, none), the next heir, sales and
## enchantments; the replay's `mend`; the autopilot; the panels that show it and mend.
## Run: godot --headless --path . -s res://tests/test_game_wear.gd
extends SceneTree

const ShopPanel := preload("res://ui/play/shop_panel.gd")
const CraftPanel := preload("res://ui/play/craft_panel.gd")
const StatusPane := preload("res://ui/play/status_pane.gd")
const FigurePane := preload("res://ui/play/figure_pane.gd")
const PackPane := preload("res://ui/play/pack_pane.gd")

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	test_data()
	test_fights()
	test_share()
	test_repair()
	test_heirloom()
	test_old_house()
	test_saves()
	test_passing()
	test_replay()
	test_bot()
	await test_panels()
	print("wear tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(town: String = "kingshold") -> GameDynasty:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world.visit(town)
	d.heir.level = 20
	d.heir.gold = 5000
	d.heir.inventory.clear()
	d.heir.equipment = {"weapon": "steel_sword", "armor": "plate_armor", "trinket": "copper_ring"}
	d.heir.full_heal()
	return d


## Settles a fight with `result` as the battle would leave it.
func fight(d: GameDynasty, result: String) -> Array:
	d.start_hunt("hunt")
	d.battle.result = result
	if result == "victory":
		for e in d.battle.enemies:
			e["hp"] = 0
	return d.finish_battle()


func test_data() -> void:
	ok(GameWear.validate().is_empty(), "the data is sound: %s" % str(GameWear.validate()))
	var saved: Dictionary = GameWear.data().duplicate(true)
	var breaks := {
		"a band that gives more": func(t): t["bands"][3]["share"] = 0.95,
		"a band that takes everything": func(t): t["bands"][3]["share"] = 0.0,
		"bands out of order": func(t): t["bands"][1]["from"] = 0.9,
		"gear that wears out at once": func(t): t["settings"]["full"] = 2,
		"mending dearer than buying": func(t): t["settings"]["repair_share"] = 2.0,
		"a slot that is none": func(t): t["settings"]["slots"] = ["hat"],
		"a missing line": func(t): t["text"].erase("mended"),
		"no such service": func(t): t["settings"]["needs_service"] = "nowhere",
	}
	for what in breaks:
		(breaks[what] as Callable).call(GameWear.data())
		ok(not GameWear.validate().is_empty(), "%s is caught" % what)
		GameWear._cache = saved.duplicate(true)
	ok(GameWear.validate().is_empty(), "and the data is put back")


func test_fights() -> void:
	var d := dyn()
	d.heir.inventory = ["iron_sword"]
	ok(d.gear_gen == GameWear.GEAR_GEN and d.heir.gear_wear.is_empty() and GameWear.condition(d.heir, "steel_sword") == 100, "a new house's gear is as new, and will wear")
	fight(d, "fled")
	ok(d.heir.gear_wear == {"steel_sword": 1, "plate_armor": 1}, "a fight wears the weapon and the armour worn in it, nothing else: %s" % str(d.heir.gear_wear))
	d.heir.unkillable = true
	var saved := float(GameData.balance["death_chance_on_defeat"])
	GameData.balance["death_chance_on_defeat"] = 0.0
	fight(d, "defeat")
	GameData.balance["death_chance_on_defeat"] = saved
	ok(GameWear.wear_of(d.heir, "steel_sword") == 4, "a lost one wears them more")
	# from as new to badly worn is many fights, told once as it happens; then on to worn out, and there it stays
	var told := 0
	d.heir.gear_wear.clear()
	var first := 0
	for i in 150:
		var lines := GameWear.after_battle(d, "victory")
		told += lines.size()
		if not lines.is_empty() and first == 0:
			first = i + 1
	ok(first >= 30, "badly worn only after many fights (%d)" % first)
	ok(told == 4, "each piece is told of twice: badly worn, worn out (%d lines)" % told)
	ok(GameWear.condition(d.heir, "steel_sword") == 0 and GameItems.equipped(d.heir, "weapon") == "steel_sword" and GameItems.equipped(d.heir, "armor") == "plate_armor", "worn out, it is still worn: nothing vanishes")
	ok(d.heir.inventory == ["iron_sword"], "and the pack is as it was")


func test_share() -> void:
	var d := dyn()
	var h := d.heir
	var full := GameWear.full()
	var sword := h.trait_total("melee_damage")
	var def := h.defense()
	var attack := h.attack_power()
	h.gear_wear = {"steel_sword": int(full * 0.7), "plate_armor": int(full * 0.7)}
	ok(h.trait_total("melee_damage") == sword and h.defense() == def and h.attack_power() == attack and GameWear.note(d) == "", "well used, it gives all it gave")
	var bare := h.equipment["weapon"] as String
	h.equipment["weapon"] = ""
	var without := h.trait_total("melee_damage")
	h.equipment["weapon"] = bare
	h.gear_wear["steel_sword"] = full - 5
	var share := GameWear.share_of(h, "steel_sword")
	ok(share < 1.0 and is_equal_approx(h.trait_total("melee_damage") - without, (sword - without) * share), "badly worn, part of its bonus is lost")
	ok(h.attack_power() < attack and h.attack_power() > 0.0, "and the blow is weaker")
	ok(GameWear.note(d).contains("Steel Sword") and GameWear.line(d, "steel_sword").contains("until it is mended"), "the warning names it: %s" % GameWear.note(d))
	h.gear_wear["plate_armor"] = full
	ok(GameWear.note(d).contains("Steel Sword and Plate Armor"), "and both when both are: %s" % GameWear.note(d))
	# a drawback is not eased by wear
	ok(is_equal_approx(GameItems.item_def("plate_armor")["effects"][2]["value"], -0.04), "(plate slows the reflexes)")
	var worn_reflex := h.trait_total("reflexes")
	h.gear_wear.clear()
	ok(is_equal_approx(h.trait_total("reflexes"), worn_reflex), "a drawback stays whole")
	# health keeps its share when armour that adds health goes bad and is mended
	h.full_heal()
	h.gear_wear = {"plate_armor": int(ceil(full * 0.75)) - 1}
	GameWear.after_battle(d, "victory")
	ok(h.hp == h.max_hp(), "a hale heir stays hale as the armour goes bad")
	GameWear.repair(d, "plate_armor")
	ok(h.hp == h.max_hp(), "and as it is mended")


func test_repair() -> void:
	var d := dyn()
	var h := d.heir
	ok(GameWear.worn_pieces(d).is_empty() and GameWear.why_not(d, "steel_sword") != "" and GameWear.cost(d, "steel_sword") == 0, "there is nothing to mend on a new sword")
	h.inventory = ["iron_sword"]
	h.gear_wear = {"steel_sword": 45, "iron_sword": 10}
	ok(GameWear.worn_pieces(d) == ["steel_sword", "iron_sword"], "what is worn first, then the pack")
	var cost := GameWear.cost(d, "steel_sword")
	ok(cost > 0 and cost < GameItems.price(d, "steel_sword") / 4, "mending costs far less than buying (%d against %d)" % [cost, GameItems.price(d, "steel_sword")])
	h.gear_wear["steel_sword"] = 20
	ok(GameWear.cost(d, "steel_sword") < cost, "and less the less it is worn")
	h.gear_wear["steel_sword"] = 45
	ok(GameWear.cost(d, "steel_sword", "home") < cost, "the family's own forge charges less")
	h.gold = cost - 1
	var r := GameWear.repair(d, "steel_sword")
	ok(not r["ok"] and h.gold == cost - 1 and GameWear.wear_of(h, "steel_sword") == 45, "no gold, no mending: %s" % r["text"])
	h.gold = 1000
	r = GameWear.repair(d, "steel_sword")
	ok(r["ok"] and h.gold == 1000 - cost and GameWear.condition(h, "steel_sword") == 100 and not h.gear_wear.has("steel_sword"), "mended for the price asked: %s" % r["text"])
	ok(GameWear.repair(d, "iron_sword")["ok"] and h.gear_wear.is_empty(), "a piece in the pack is mended too")
	h.gear_wear = {"steel_sword": 45}
	ok(not GameWear.repair(d, "oak_staff")["ok"], "not a thing the heir does not have")
	d.world.location = "whisperwood"
	ok(not d.world.has_service("forge") and not GameWear.repair(d, "steel_sword")["ok"] and GameWear.repair(d, "steel_sword", "home")["ok"], "away from a town only the family's own forge mends")
	h.gear_wear = {"steel_sword": 45}
	d.world.visit("kingshold")
	d.start_hunt("hunt")
	ok(not GameWear.repair(d, "steel_sword")["ok"], "not in a fight")


func test_heirloom() -> void:
	var d := dyn()
	var h := d.heir
	h.equipment["weapon"] = "sunblade"
	for i in 200:
		GameWear.after_battle(d, "defeat")
	ok(GameItems.equipped(h, "weapon") == "sunblade" and GameWear.is_heirloom("sunblade") and GameWear.condition(h, "sunblade") == 0, "an heirloom wears out but is never lost")
	h.gold = 100000
	var fair := GameWear.cost(d, "sunblade")
	h.gold = 3
	ok(fair > 3 and GameWear.cost(d, "sunblade") == 3 and GameWear.repair(d, "sunblade")["ok"] and h.gold == 0 and GameWear.condition(h, "sunblade") == 100, "a poor heir's heirloom is mended for what gold there is")
	h.gear_wear["sunblade"] = 60
	ok(GameWear.repair(d, "sunblade")["ok"] and h.gold == 0, "even for none")


func test_old_house() -> void:
	var d := dyn()
	d.gear_gen = 0
	ok(not d.to_dict().has("gear_gen"), "a house from before the rules writes nothing of them")
	var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(old.gear_gen == 0, "and loads as one")
	for i in 5:
		fight(old, "fled")
	for i in 100:
		GameWear.after_battle(old, "defeat")
	ok(old.heir.gear_wear.is_empty() and GameWear.condition(old.heir, "steel_sword") == 100 and GameWear.line(old, "steel_sword") == "" and not old.heir.to_dict().has("gear_wear"), "its gear stays in full condition")


func test_saves() -> void:
	var d := dyn()
	ok(not d.heir.to_dict().has("gear_wear") and d.to_dict()["gear_gen"] == GameWear.GEAR_GEN, "nothing worn, nothing saved but the rules' mark")
	d.heir.gear_wear = {"steel_sword": 12, "plate_armor": 50}
	var text := JSON.stringify(d.to_dict())
	var back := GameDynasty.from_dict(JSON.parse_string(text))
	ok(back.heir.gear_wear == {"steel_sword": 12, "plate_armor": 50} and back.gear_gen == GameWear.GEAR_GEN, "the wear is saved and read back")
	ok(back.heir.to_dict()["gear_wear"].keys() == ["plate_armor", "steel_sword"], "in a fixed order")
	for junk in [5, "x", [1], null, {"steel_sword": "x"}, {"steel_sword": -4}, {"steel_sword": NAN}, {"nothing_known": 5}, {"copper_ring": 5}, {"willowbark_tonic": 9}]:
		ok(GameWear.load_state(junk).is_empty(), "damaged wear counts as none: %s" % str(junk))
	ok(GameWear.load_state({"steel_sword": 999999}) == {"steel_sword": GameWear.full()}, "too much is held to the most")
	for junk in ["x", null, NAN, INF, [1], -3]:
		ok(GameWear.load_gear_gen(junk) == 0, "a damaged mark is an old house's: %s" % str(junk))
	ok(GameWear.load_gear_gen(99) == GameWear.GEAR_GEN, "a newer one is this game's newest")


func test_passing() -> void:
	# sold, it is forgotten; a new one is new
	var d := dyn()
	var h := d.heir
	h.inventory = ["iron_sword"]
	h.gear_wear = {"iron_sword": 30, "steel_sword": 5}
	GameItems.sell(d, "iron_sword")
	ok(not h.gear_wear.has("iron_sword") and h.gear_wear.has("steel_sword"), "a piece sold takes its wear with it")
	h.inventory = ["iron_sword"]
	h.gear_wear["iron_sword"] = 30
	GameCarry.drop(d, "iron_sword")
	ok(not h.gear_wear.has("iron_sword"), "and one left behind")
	# one put in a bag keeps it
	h.inventory = ["iron_sword", "satchel"]
	h.gear_wear["iron_sword"] = 30
	GameBags.normalize(h)
	var bag := str(h.inventory.filter(func(x): return GameBags.is_bag(str(x)))[0])
	GameBags.put(h, "iron_sword", bag)
	GameWear.after_battle(d, "victory")
	ok(GameWear.wear_of(h, "iron_sword") == 30, "a worn sword in a bag is still worn")
	# an enchantment's new id
	h.gear_wear = {"steel_sword": 22}
	h.equipment["weapon"] = "iron_mace"
	GameWear.rename(h, "steel_sword", "iron_mace")
	ok(h.gear_wear == {"iron_mace": 22}, "a piece made into another is as worn as it was")
	# the next heir
	var p := dyn()
	p.heir.gear_wear = {"steel_sword": 33}
	p._die("old age")
	p.choose_heir(0)
	ok(p.heir.gear_wear == {"steel_sword": 33} and GameItems.equipped(p.heir, "weapon") == "steel_sword", "the next heir takes it up as worn as it was left")


func test_replay() -> void:
	var rec := GameReplay.begin(3, "Tess", "warrior", "faetouched")
	rec.bot_on(500)
	var worn: bool = not rec.dynasty.heir.gear_wear.is_empty() or rec.dynasty.journal.any(func(l): return "mended" in str(l))
	ok(worn, "(gear wore in the run)")
	var back := GameReplay.play(GameReplay.from_text(rec.to_text())["replay"])
	ok(back["ok"], "a run whose gear wears plays back the same: %s" % str(back["error"]))
	# the player's own mending
	var d := dyn()
	d.heir.gear_wear = {"steel_sword": 45}
	ok(not GameReplay.apply(d, {"op": "mend"})["ok"] and not GameReplay.apply(d, {"op": "mend", "item": "oak_staff"})["ok"], "a mending of nothing is refused")
	ok(not GameReplay.apply(d, {"op": "mend", "item": "steel_sword", "home": true})["ok"], "at home only with a forge built there")
	ok(GameReplay.apply(d, {"op": "mend", "item": "steel_sword"})["ok"] and d.heir.gear_wear.is_empty(), "a mending runs")


func test_bot() -> void:
	var d := dyn()
	d.heir.gear_wear = {"steel_sword": 20, "plate_armor": 50}
	GameWear.bot_tick(d)
	ok(d.heir.gear_wear == {"steel_sword": 20}, "the autopilot mends what is badly worn and leaves the rest")
	d.heir.gear_wear = {"steel_sword": 60}
	d.heir.gold = 5
	GameWear.bot_tick(d)
	ok(d.heir.gold == 5 and GameWear.wear_of(d.heir, "steel_sword") == 60, "but not with its last gold")


func _named(root: Node, name: String) -> Array:
	return root.find_children(name + "*", "", true, false).filter(func(n): return not n.is_queued_for_deletion())


func test_panels() -> void:
	var d := dyn()
	d.heir.gear_wear = {"steel_sword": 50, "plate_armor": 5}
	var shop := ShopPanel.new()
	shop.dynasty = d
	shop.start_tab = "forge"
	root.add_child(shop)
	await _frames(2)
	var keys := _named(shop, "Mend")
	ok(keys.size() == 2 and keys.all(func(b): return not b.disabled and b.focus_mode == Control.FOCUS_ALL), "the forge's tab has a Mend key for each piece, within a pad's reach (%d)" % keys.size())
	(keys[0] as Button).pressed.emit()
	await _frames(2)
	ok(not d.heir.gear_wear.has("steel_sword") and _named(shop, "Mend").size() == 1, "pressing it mends the piece and the row goes")
	shop.queue_free()
	d.heir.gear_wear = {"steel_sword": 50}
	var work := CraftPanel.new()
	work.dynasty = d
	work.forge = "home"
	root.add_child(work)
	await _frames(2)
	keys = _named(work, "Mend").filter(func(n): return n is Button)
	ok(keys.size() == 1, "the workshop has one too")
	(keys[0] as Button).pressed.emit()
	await _frames(2)
	ok(d.heir.gear_wear.is_empty() and work.note.text.contains("mended"), "and it mends: %s" % work.note.text)
	work.queue_free()
	var status := StatusPane.new()
	status.dynasty = d
	root.add_child(status)
	await _frames(2)
	ok(not status._load_note.visible and not status._wear_note.visible, "all well: the status pane says nothing of loads or wear")
	d.heir.gear_wear = {"steel_sword": 50}
	while GameCarry.pace(d.heir) == 1.0:
		d.heir.inventory.append("iron_sword")
	status.refresh()
	ok(status._load_note.visible and status._load_note.text.begins_with("Heavy load") and status._wear_note.visible and status._wear_note.text.contains("badly worn"), "it says why the walk is slow and what wants mending: %s / %s" % [status._load_note.text, status._wear_note.text])
	status.queue_free()
	var fig := FigurePane.new()
	fig.dynasty = d
	root.add_child(fig)
	await _frames(2)
	ok(_named(fig, "Condition").size() == 2 and _named(fig, "LoadLine").size() == 1, "the figure pane shows each piece's condition, and the load")
	fig.queue_free()
	var pack := PackPane.new()
	pack.dynasty = d
	root.add_child(pack)
	await _frames(2)
	d.heir.gear_wear["iron_sword"] = 50
	pack._pick("iron_sword")
	ok(pack._actions.get_children().any(func(c): return c is Label and "badly worn" in c.text), "the pack says the chosen piece's condition")
	ok(GameInventory.tooltip(d, "iron_sword").contains("Condition 17%, badly worn"), "and so does its tooltip: %s" % GameInventory.tooltip(d, "iron_sword"))
	pack.queue_free()
	await _frames(2)
