## The pack's housekeeping (data/items/inventory.json): sorting, moving a thing to another square, comparing a piece of gear with what is
## worn (the tooltip's "against the sword you wear"), and the Sell junk button's idea of junk. Pure functions of the heir's state: nothing
## here draws a die, and nothing is saved that was not saved before (the pack and the bags keep the order they are given), so
## the autopilot, which never calls it, plays as it did.
class_name GameInventory
extends RefCounted

const PATH := "res://data/items/inventory.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func sorts() -> Array:
	return data()["sorts"]


static func sort_label(mode: String) -> String:
	for s in sorts():
		if str(s["id"]) == mode:
			return str(s["label"])
	return mode


# ---------------------------------------------------------------- sorting and moving

## Negative when `a` goes before `b` under `mode`.
static func _before(a: String, b: String, mode: String) -> int:
	var c := 0
	match mode:
		"name":
			c = 0
		"value":
			c = signi(int(GameItems.item_def(b).get("price", 0)) - int(GameItems.item_def(a).get("price", 0)))
		"weight":
			c = signi(GameItems.weight_of(b) - GameItems.weight_of(a))
		_:   # kind: the shop's shelf order, then the cheaper tier first
			c = signi(_shelf(a) - _shelf(b))
			if c == 0:
				c = signi(int(GameItems.item_def(a).get("tier", 1)) - int(GameItems.item_def(b).get("tier", 1)))
			if c == 0:
				c = signi(int(GameItems.item_def(a).get("price", 0)) - int(GameItems.item_def(b).get("price", 0)))
	if c == 0:
		c = signi(GameItems.item_name(a).naturalnocasecmp_to(GameItems.item_name(b)))   # then by name, so equal things sit together
	if c == 0:
		c = signi(a.naturalnocasecmp_to(b))
	return c


static func _shelf(id: String) -> int:
	if GameBags.is_bag(id):
		return GameItems.SHELF.size()
	var at := GameItems.SHELF.find(GameItems.kind_of(id))
	return at if at >= 0 else GameItems.SHELF.size() + 1


## `ids` in the order `mode` gives (a new array; the input is left alone).
static func sorted(ids: Array, mode: String) -> Array:
	var out := ids.duplicate()
	out.sort_custom(func(a, b): return _before(str(a), str(b), mode) < 0)
	return out


## The pack (or, with `bag`, what that bag holds) put in the order `mode` gives. The line to tell.
static func sort(d: GameDynasty, mode: String, bag: String = "") -> String:
	var h := d.heir
	GameBags.normalize(h)
	if bag == "":
		h.inventory = sorted(h.inventory, mode)
		return text("sorted", {"name": h.name, "sort": sort_label(mode).to_lower()})
	if GameBags.where(h, bag) == null:
		return text("no_move")
	h.bags[bag] = sorted(GameBags.contents(h, bag), mode)
	return text("sorted_bag", {"name": h.name, "bag": GameItems.item_name(bag), "sort": sort_label(mode).to_lower()})


## Moves the thing at square `from` to square `to` of the pack (or of one bag): the ones between shift along. A `to` past the end
## puts the thing last. False when `from` holds nothing.
static func move(d: GameDynasty, from: int, to: int, bag: String = "") -> bool:
	var h := d.heir
	GameBags.normalize(h)
	var arr: Array = h.inventory.duplicate() if bag == "" else GameBags.contents(h, bag)
	if from < 0 or from >= arr.size() or to < 0:
		return false
	to = mini(to, arr.size() - 1)
	var id: Variant = arr[from]
	arr.remove_at(from)
	arr.insert(to, id)
	if bag == "":
		h.inventory = arr
	else:
		h.bags[bag] = arr
	return true


# ---------------------------------------------------------------- comparing gear

## What an item's effects add up to, stat by stat.
static func totals(id: String) -> Dictionary:
	var out := {}
	for e in GameItems.item_def(id).get("effects", []):
		out[str(e["stat"])] = float(out.get(str(e["stat"]), 0.0)) + float(e["value"])
	return out


## `id` against what is worn in its slot: {"worn": id or "", "verdict": better|worse|same|mixed|empty|none, "deltas": [{stat, value}]}.
## `empty` is a slot with nothing worn; `none` is for what is not gear.
static func compare(d: GameDynasty, id: String) -> Dictionary:
	var slot := GameItems.slot_of(id)
	if slot not in GameItems.SLOTS:
		return {"worn": "", "verdict": "none", "deltas": []}
	var worn := GameItems.equipped(d.heir, slot)
	if worn == "":
		return {"worn": "", "verdict": "empty", "deltas": []}
	var mine := totals(id)
	var theirs := totals(worn)
	var stats: Array = mine.keys()
	for s in theirs:
		if s not in stats:
			stats.append(s)
	stats.sort()
	var eps := float(data()["settings"]["same_epsilon"])
	var deltas: Array = []
	var up := false
	var down := false
	for s in stats:
		var v := float(mine.get(s, 0.0)) - float(theirs.get(s, 0.0))
		if absf(v) <= eps:
			continue
		deltas.append({"stat": s, "value": v})
		if v > 0.0:
			up = true
		else:
			down = true
	var verdict := "same" if deltas.is_empty() else ("mixed" if up and down else ("better" if up else "worse"))
	return {"worn": worn, "verdict": verdict, "deltas": deltas}


## The tooltip's comparison line for a piece of gear in the pack ("" for anything else, and for the piece that is worn).
static func compare_text(d: GameDynasty, id: String) -> String:
	if id not in d.heir.inventory:
		return text("worn_here") if id in d.heir.equipment.values() else ""
	var c := compare(d, id)
	match str(c["verdict"]):
		"none":
			return ""
		"empty":
			return text("nothing_worn")
		"same":
			return text("versus", {"worn": GameItems.item_name(str(c["worn"])), "delta": text("same")})
	return text("versus", {"worn": GameItems.item_name(str(c["worn"])), "delta": "%s (%s)" % [GameItems.describe_effects(c["deltas"]), text(str(c["verdict"]))]})


## An item's tooltip: its name and effects, then how it stands against what is worn.
static func tooltip(d: GameDynasty, id: String) -> String:
	var base := "%s\n%s" % [GameItems.item_name(id), GameItems.describe(id)]
	var worn := GameWear.line(d, id)   # its condition ("" for what does not wear)
	if worn != "":
		base += "\n" + worn
	var set_in := GameGems.line(d.heir, id) if d != null else ""
	if set_in != "":
		base += "\n" + set_in
	var cmp := compare_text(d, id) if d != null else ""
	return base if cmp == "" else base + "\n" + cmp


# ---------------------------------------------------------------- junk

## Whether a piece in the pack is junk: gear that is no better than what is worn in its slot in anything (worse or the same), and
## not unique and not a bag.
static func is_junk(d: GameDynasty, id: String) -> bool:
	var def := GameItems.item_def(id)
	if def.is_empty() or d.heir.gems.has(id) or bool(def.get("unique", false)) or GameBags.is_bag(id) or id not in d.heir.inventory:
		return false
	if GameItems.slot_of(id) not in GameItems.SLOTS:
		return false
	return str(compare(d, id)["verdict"]) in ["worse", "same"]


## The pack's junk, one entry for each piece (a spare copy counts), in the pack's order.
static func junk(d: GameDynasty) -> Array:
	GameBags.normalize(d.heir)
	return d.heir.inventory.filter(func(id): return is_junk(d, str(id)))


## What selling the junk would bring.
static func junk_gold(d: GameDynasty) -> int:
	var g := 0
	for id in junk(d):
		g += GameItems.sell_price(d, str(id))
	return g


## The button's label under it: "3 spare for 45 gold", "" with none.
static func junk_hint(d: GameDynasty) -> String:
	var j := junk(d)
	return "" if j.is_empty() else text("junk_hint", {"n": j.size(), "gold": GameText.num(junk_gold(d))})


## Why junk cannot be sold here ("" when it can).
static func why_not_sell(d: GameDynasty) -> String:
	return text("no_shop", {"place": d.world.here()["name"]}) if GameItems.shops_here(d).is_empty() else ""


## Sells every piece of junk (the same sale as selling each by hand, GameItems.sell). The line to tell.
static func sell_junk(d: GameDynasty) -> String:
	var why := why_not_sell(d)
	if why != "":
		return why
	var n := 0
	var gold := 0
	for id in junk(d):
		var price := GameItems.sell_price(d, str(id))
		var before := d.heir.inventory.size()
		GameItems.sell(d, str(id))
		if d.heir.inventory.size() < before:
			n += 1
			gold += price
	if n == 0:
		return text("junk_none")
	return text("junk_one" if n == 1 else "junk_sold", {"name": d.heir.name, "n": n, "gold": GameText.num(gold)})


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	if dat.is_empty() or not dat.has("settings") or not dat.has("text") or not dat.has("sorts"):
		return ["inventory.json: needs settings, sorts and text"]
	for k in ["sorted", "sorted_bag", "moved", "no_move", "worn_here", "nothing_worn", "versus", "same", "better", "worse", "mixed", "junk_none", "junk_sold", "junk_one", "junk_hint", "no_shop"]:
		if not dat["text"].has(k):
			bad.append("inventory.json: text.%s is missing" % k)
	if float(dat["settings"].get("same_epsilon", -1.0)) < 0.0:
		bad.append("inventory.json: settings.same_epsilon is missing or negative")
	var seen := {}
	for s in dat["sorts"]:
		var id := str(s.get("id", ""))
		if id == "" or str(s.get("label", "")) == "":
			bad.append("inventory.json: every sort needs an id and a label")
		if seen.has(id):
			bad.append("inventory.json: sort '%s' is listed twice" % id)
		seen[id] = true
	if dat["sorts"].is_empty():
		bad.append("inventory.json: there must be at least one sort")
	return bad
