## The pack's housekeeping (data/items/inventory.json, GameInventory): the data; sorting the pack and a bag (stable, four ways); moving a
## thing to another square; comparing gear with what is worn (better, worse, same, mixed, nothing worn) and the tooltip that says it; what
## counts as junk and the Sell junk button (the same sale as selling by hand, refused with no shop); the pack pane's Sort and Sell junk
## buttons, a drag that reorders, and the pad's X and Y; that nothing of it changes a save or a fight.
## Run: godot --headless --path . -s res://tests/test_game_inventory.gd
extends SceneTree

const PackPane := preload("res://ui/play/pack_pane.gd")
const ItemSlot := preload("res://ui/play/item_slot.gd")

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
	test_sort()
	test_move()
	test_compare()
	test_junk()
	test_saves()
	await test_pane()
	print("inventory tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn() -> GameDynasty:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.heir.gold = 1000
	d.heir.inventory.clear()
	for slot in GameItems.SLOTS:
		d.heir.equipment[slot] = ""
	d.heir.equipment["weapon"] = "steel_sword"
	return d


func test_data() -> void:
	ok(GameInventory.validate().is_empty(), "the data is sound: %s" % str(GameInventory.validate()))
	var saved: Dictionary = GameInventory.data().duplicate(true)
	GameInventory._cache["text"].erase("junk_hint")
	GameInventory._cache["sorts"].append(GameInventory._cache["sorts"][0].duplicate())
	ok(GameInventory.validate().size() == 2, "a missing line and a sort listed twice are both caught")
	GameInventory._cache = saved


func test_sort() -> void:
	var d := dyn()
	d.heir.inventory = ["copper_ring", "steel_sword", "iron_sword", "leather_armor", "copper_ring", "chainmail"]
	var before := d.heir.inventory.duplicate()
	var line := GameInventory.sort(d, "kind")
	ok(d.heir.inventory == ["iron_sword", "steel_sword", "leather_armor", "chainmail", "copper_ring", "copper_ring"], "by kind: weapons, armour, trinkets, the cheaper tier first (%s)" % str(d.heir.inventory))
	ok(line.contains("kind") and line.contains("Tess"), "and the line says how (%s)" % line)
	GameInventory.sort(d, "name")
	ok(d.heir.inventory == ["chainmail", "copper_ring", "copper_ring", "iron_sword", "leather_armor", "steel_sword"], "by name: A to Z")
	GameInventory.sort(d, "value")
	ok(d.heir.inventory[0] == "steel_sword" and d.heir.inventory[1] == "chainmail" and d.heir.inventory[-1] == "copper_ring", "by value: the dearest first (%s)" % str(d.heir.inventory))
	GameInventory.sort(d, "weight")
	ok(d.heir.inventory[0] == "chainmail" and d.heir.inventory[-1] == "copper_ring", "by weight: the heaviest first")
	var a := GameInventory.sorted(before, "name")
	var b := GameInventory.sorted(a, "name")
	ok(a == b and before[0] == "copper_ring", "sorting twice changes nothing more, and sorted() leaves its input alone")
	d.heir.inventory = ["satchel", "iron_sword"]
	GameBags.normalize(d.heir)
	var bag: String = ""
	for id in d.heir.inventory:
		if GameBags.is_bag(str(id)):
			bag = str(id)
	GameBags.put(d.heir, "iron_sword", bag)
	d.heir.bags[bag] = ["steel_sword", "copper_ring", "iron_sword"]
	GameInventory.sort(d, "name", bag)
	ok(GameBags.contents(d.heir, bag) == ["copper_ring", "iron_sword", "steel_sword"], "a bag sorts its own things (%s)" % str(GameBags.contents(d.heir, bag)))
	ok(GameInventory.sort(d, "name", "nosuch#9") == GameInventory.text("no_move"), "a bag that is not there is refused")


func test_move() -> void:
	var d := dyn()
	d.heir.inventory = ["a_1", "a_2", "a_3", "a_4"]
	ok(GameInventory.move(d, 0, 2) and d.heir.inventory == ["a_2", "a_3", "a_1", "a_4"], "the first goes to the third place, the rest shift (%s)" % str(d.heir.inventory))
	ok(GameInventory.move(d, 3, 0) and d.heir.inventory == ["a_4", "a_2", "a_3", "a_1"], "and the last to the first")
	ok(GameInventory.move(d, 0, 99) and d.heir.inventory == ["a_2", "a_3", "a_1", "a_4"], "past the end is the end")
	ok(not GameInventory.move(d, 9, 0) and not GameInventory.move(d, -1, 0) and not GameInventory.move(d, 0, -1), "a square with nothing in it, or none, is refused")
	ok(d.heir.inventory.size() == 4, "nothing is lost or made")


func test_compare() -> void:
	var d := dyn()
	d.heir.inventory = ["iron_sword", "wrights_edge", "oak_staff", "notched_falchion", "padded_robe"]
	ok(GameInventory.compare(d, "iron_sword")["verdict"] == "worse", "an iron sword is worse than the steel one worn")
	ok(GameInventory.compare(d, "wrights_edge")["verdict"] == "better", "a wright's edge is better")
	ok(GameInventory.compare(d, "oak_staff")["verdict"] == "mixed", "a staff does other things: mixed")
	ok(GameInventory.compare(d, "notched_falchion")["verdict"] == "same", "a falchion does what the sword does")
	ok(GameInventory.compare(d, "padded_robe")["verdict"] == "empty", "nothing is worn on the body")
	ok(GameInventory.compare(d, "")["verdict"] == "none", "what is not gear is not compared")
	var worse: Array = GameInventory.compare(d, "iron_sword")["deltas"]
	ok(worse.size() == 1 and str(worse[0]["stat"]) == "melee_damage" and is_equal_approx(float(worse[0]["value"]), -0.1), "the difference is -10% melee damage")
	var t := GameInventory.tooltip(d, "iron_sword")
	ok(t.begins_with("Iron Sword\n") and t.contains("Steel Sword you wear") and t.contains("-10%") and t.contains("worse"), "the tooltip says so (%s)" % t.replace("\n", " | "))
	ok(GameInventory.tooltip(d, "wrights_edge").contains("better"), "and better")
	ok(GameInventory.tooltip(d, "notched_falchion").contains("no different"), "and no different")
	ok(GameInventory.tooltip(d, "padded_robe").contains("Nothing is worn"), "and nothing worn")
	ok(GameInventory.tooltip(d, "steel_sword").ends_with("Worn."), "the worn piece says Worn")
	ok(GameInventory.tooltip(null, "iron_sword") == "Iron Sword\n" + GameItems.describe("iron_sword"), "with no dynasty it is the plain tooltip")
	d.heir.equipment["weapon"] = ""
	ok(GameInventory.compare(d, "iron_sword")["verdict"] == "empty", "with the slot empty everything is an upgrade")


func test_junk() -> void:
	var d := dyn()
	d.heir.equipment["armor"] = "chainmail"
	d.heir.inventory = ["iron_sword", "iron_sword", "wrights_edge", "oak_staff", "notched_falchion", "dead_mans_hauberk", "leather_armor", "sunblade", "satchel", "copper_ring"]
	GameBags.normalize(d.heir)
	var j := GameInventory.junk(d)
	var names := j.map(func(id): return GameItems.item_name(str(id)))
	ok(j.size() == 4, "junk: both iron swords, the falchion and a hauberk just like the chainmail (%s)" % str(names))
	ok("wrights_edge" not in j and "oak_staff" not in j and "sunblade" not in j and "copper_ring" not in j and "leather_armor" not in j, "a better piece, a mixed one, a unique one and a trinket with nothing worn are kept")
	ok(not GameInventory.is_junk(d, "satchel") and not GameInventory.is_junk(d, "steel_sword"), "a bag and the worn piece are not junk")
	var gold := 0
	for id in j:
		gold += GameItems.sell_price(d, str(id))
	ok(GameInventory.junk_gold(d) == gold and GameInventory.junk_hint(d).contains("4 spare"), "the hint says how many and for what (%s)" % GameInventory.junk_hint(d))
	var had := d.heir.gold
	var count := d.heir.inventory.size()
	var line := GameInventory.sell_junk(d)
	ok(d.heir.gold == had + gold and d.heir.inventory.size() == count - 4, "selling junk pays what selling each by hand would (%d gold)" % (d.heir.gold - had))
	ok(line.contains("4 spare things") and line.contains("Tess"), "and says so (%s)" % line)
	ok("wrights_edge" in d.heir.inventory and "oak_staff" in d.heir.inventory and "sunblade" in d.heir.inventory, "the rest is still in the pack")
	ok(GameInventory.junk_hint(d) == "" and GameInventory.sell_junk(d) == GameInventory.text("junk_none"), "no junk is left, and the button says so")
	d.heir.inventory = ["iron_sword"]
	ok(GameInventory.sell_junk(d).contains("a spare thing"), "one piece reads in the singular")
	# no shop
	var d2 := dyn()
	d2.heir.inventory = ["iron_sword"]
	var here: Dictionary = d2.world.here()
	var saved: Array = (here["services"] as Array).duplicate() if here.has("services") else []
	if here.has("services"):
		here["services"] = []
	if GameItems.shops_here(d2).is_empty():
		ok(GameInventory.sell_junk(d2) == GameInventory.why_not_sell(d2) and d2.heir.inventory == ["iron_sword"], "with no shop in town nothing is sold, and the reason is given")
	else:
		ok(true, "(this town's shops cannot be closed from here)")
	if here.has("services"):
		here["services"] = saved


func test_saves() -> void:
	var d := dyn()
	d.heir.inventory = ["iron_sword", "copper_ring", "wrights_edge"]
	GameInventory.sort(d, "value")
	var back := GameDynasty.from_dict(d.to_dict())
	ok(back.heir.inventory == d.heir.inventory, "the order the pack was sorted into is kept by a save and load")
	var old := d.to_dict()
	ok(not JSON.stringify(old).contains("sort"), "nothing about sorting is saved: the order is all there is")


func _pane(d: GameDynasty, bag: String = "") -> Control:
	var p: Control = PackPane.new()
	p.dynasty = d
	p.bag = bag
	root.add_child(p)
	return p


func _find_button(n: Node, label: String) -> Button:
	if n is Button and (n as Button).text == label:
		return n
	for c in n.get_children():
		var f := _find_button(c, label)
		if f != null:
			return f
	return null


func _slots(n: Node, out: Array) -> void:
	if n is ItemSlot:
		out.append(n)
	for c in n.get_children():
		_slots(c, out)


func test_pane() -> void:
	root.size = Vector2i(1280, 720)
	var d := dyn()
	d.heir.inventory = ["copper_ring", "iron_sword", "chainmail", "notched_falchion"]
	var p := _pane(d)
	await _frames(3)
	ok(p.has_meta("pad_context") and p.get_meta("pad_context") == "pack", "the pane tells the pad's hints it is the pack")
	ok(_find_button(p, "Sort") == null and _find_button(p, "Name") != null and _find_button(p, "Weight") != null, "it has a button for each way to sort")
	var sell := _find_button(p, "Sell junk")
	ok(sell != null and not sell.disabled, "and Sell junk, ready: two pieces are spare")
	ok(sell.tooltip_text.contains("spare"), "its tooltip says how many (%s)" % sell.tooltip_text)
	_find_button(p, "Name").pressed.emit()
	await _frames(2)
	ok(d.heir.inventory == ["chainmail", "copper_ring", "iron_sword", "notched_falchion"], "Name sorts the pack (%s)" % str(d.heir.inventory))
	var slots: Array = []
	_slots(p, slots)
	var filled := slots.filter(func(s): return s.item != "")
	ok(filled.size() == 4 and filled[0].focus_mode == Control.FOCUS_ALL and filled[0].index == 0 and filled[0].container == "", "a filled square can take the pad's focus and knows its place")
	ok((filled[1] as ItemSlot).tooltip_text.contains("Nothing is worn") or (filled[1] as ItemSlot).tooltip_text.contains("you wear"), "its tooltip compares it with what is worn (%s)" % (filled[1] as ItemSlot).tooltip_text.replace("\n", " | "))
	var empties := slots.filter(func(s): return s.item == "")
	ok(empties.size() > 0 and empties[0].focus_mode == Control.FOCUS_NONE, "an empty square is skipped by the pad")
	# a drag from the first square onto the third reorders; onto an empty square it goes last
	var drag: Dictionary = (filled[0] as ItemSlot)._get_drag_data(Vector2.ZERO)
	ok(drag["index"] == 0 and drag["container"] == "", "a drag carries where it came from")
	ok((filled[2] as ItemSlot)._can_drop_data(Vector2.ZERO, drag) and not (filled[0] as ItemSlot)._can_drop_data(Vector2.ZERO, drag), "it can be dropped on another square and not on its own")
	(filled[2] as ItemSlot)._drop_data(Vector2.ZERO, drag)
	await _frames(2)
	ok(d.heir.inventory == ["copper_ring", "iron_sword", "chainmail", "notched_falchion"], "dropped on the third, it takes that place (%s)" % str(d.heir.inventory))
	slots.clear()
	_slots(p, slots)
	var empty_sq: ItemSlot = slots.filter(func(s): return s.item == "")[0]
	var drag2: Dictionary = (slots.filter(func(s): return s.item != "")[0] as ItemSlot)._get_drag_data(Vector2.ZERO)
	ok(empty_sq._can_drop_data(Vector2.ZERO, drag2), "an empty square takes a drop too")
	empty_sq._drop_data(Vector2.ZERO, drag2)
	await _frames(2)
	ok(d.heir.inventory[-1] == "copper_ring", "and the thing goes last")
	slots.clear()
	_slots(p, slots)
	empty_sq = slots.filter(func(s): return s.item == "")[0]
	ok(not empty_sq._can_drop_data(Vector2.ZERO, {"item": "iron_sword", "from": "weapon", "index": -1, "container": "?"}), "worn gear dragged here is not a reorder")
	# the pad: Y sells the junk (with the focus inside the pane), X sorts the next way
	var first: ItemSlot = (slots.filter(func(s): return s.item != "")[0])
	first.grab_focus()
	var x := InputEventJoypadButton.new()
	x.button_index = JOY_BUTTON_X
	x.pressed = true
	p._input(x)
	await _frames(2)
	ok(d.heir.inventory == GameInventory.sorted(d.heir.inventory, "kind"), "X sorts by the first way")
	slots.clear()
	_slots(p, slots)
	(slots.filter(func(s): return s.item != "")[0] as ItemSlot).grab_focus()   # (PadFocus does this when a press rebuilds the grid)
	var y := InputEventJoypadButton.new()
	y.button_index = JOY_BUTTON_Y
	y.pressed = true
	var had := d.heir.gold
	p._input(y)
	await _frames(2)
	ok(d.heir.gold > had and "iron_sword" not in d.heir.inventory and "chainmail" in d.heir.inventory, "Y sells the junk (the sword and the falchion), and keeps the rest (%s)" % str(d.heir.inventory))
	ok(_find_button(p, "Sell junk").disabled, "and the button goes grey")
	p.queue_free()
	await _frames(2)
