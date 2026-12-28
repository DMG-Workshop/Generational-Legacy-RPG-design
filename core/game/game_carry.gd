## Carry limits (roadmap item 43). The heir carries what is worn and what is in the pack, by each item's weight
## (data/items/items.json, item 42), plus a little for each healing potion; the most is `base_capacity` plus
## `per_strength` times their Strength (data/items/carry.json). Past it, nothing more is picked up by choice: a
## purchase is refused and a find is sold where it lies. Gifts from events and quests are always taken. Pure
## functions of the heir's state: nothing here draws a die, and the capacity is set so the autopilot is never
## refused, so its results and the golden digests do not move.
class_name GameCarry
extends RefCounted

const PATH := "res://data/items/carry.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## How much the heir can carry.
static func capacity(h: GameHeir) -> float:
	var cap := (float(setting("base_capacity")) + float(setting("per_strength")) * h.stat("str")) * GameSubclass.perk(h, "carry_mult")
	if not h.trials_done.is_empty():   # a Body trial's gain
		cap *= 1.0 + GameTrials.bonus(h, "carry_weight")
	GameBags.normalize(h)
	return cap + GameBags.carry_bonus(h) + h.mount_carry   # what the bags add (nothing without one) and what a mount carries


## What the heir carries now: the pack, what is worn, and the healing potions.
static func carried(h: GameHeir) -> float:
	var w := float(h.potions) * float(setting("potion_weight"))
	GameBags.normalize(h)
	for id in h.inventory:
		w += GameBags.weight(h, str(id))   # a bag counts with what is in it (an ordinary item is just its weight)
	for id in h.equipment.values():
		if str(id) != "":
			w += GameItems.weight_of(str(id))
	return w


static func room(h: GameHeir) -> float:
	return capacity(h) - carried(h)


## Whether the heir is over the limit (only a gift can do it).
static func burdened(h: GameHeir) -> bool:
	return carried(h) > capacity(h) + 0.0001


## How the load scales the time and the days of a step on foot or in the saddle: exactly 1 up to `heavy_from` of what the heir can carry, rising
## evenly to `heavy_pace` at the limit and on to `over_pace` at `over_full` of it, and never more, so an heir over the limit always walks.
## Whatever raises the limit (strength, bags, a mount, a trial) helps. Asked once a step.
static func pace(h: GameHeir) -> float:
	var share := carried(h) / maxf(0.001, capacity(h))
	var from := float(setting("heavy_from"))
	if share <= from:
		return 1.0
	if share <= 1.0:
		return lerpf(1.0, float(setting("heavy_pace")), (share - from) / (1.0 - from))
	return lerpf(float(setting("heavy_pace")), float(setting("over_pace")), minf(1.0, (share - 1.0) / (float(setting("over_full")) - 1.0)))


## What the screens say while the load slows the heir ("" while it does not): why, and by how much; `brief` for a line with little room.
static func pace_note(h: GameHeir, brief: bool = false) -> String:
	var pct := int(round((pace(h) - 1.0) * 100.0))
	return "" if pct <= 0 else text("slow_short" if brief else "slow_over" if burdened(h) else "slow_heavy", {"pct": pct, "carried": _n(carried(h)), "capacity": _n(capacity(h))})


## Whether one more of this item fits.
static func can_carry(h: GameHeir, id: String) -> bool:
	return GameItems.weight_of(id) <= room(h) + 0.0001


static func why_not(h: GameHeir, id: String) -> String:
	if can_carry(h, id):
		return ""
	return text("too_heavy", {"h": h.name, "name": GameItems.item_name(id), "weight": _n(GameItems.weight_of(id)), "carried": _n(carried(h)), "capacity": _n(capacity(h))})


## "12.4 of 61" for the screens.
static func summary(h: GameHeir) -> String:
	return GameMessages.text("life", "carried_of", {"carried": _n(carried(h)), "capacity": _n(capacity(h))})


static func _n(x: float) -> String:
	return "%.1f" % x if x < 10.0 else str(int(round(x)))


## Leaves one of an item in the pack behind. Worn gear is not dropped (take it off first). Returns the line.
static func drop(d: GameDynasty, id: String) -> String:
	var h := d.heir
	if id not in h.inventory:
		return text("cannot_drop", {"name": GameItems.item_name(id)})
	var held := GameBags.why_not_let_go(h, id)
	if held != "":
		return held   # a bag is not left behind with things in it
	h.inventory.erase(id)
	if not GameItems.owns(h, id):
		h.tainted_gear.erase(id)
	GameWear.forget(h, id)
	return GameItems._with(GameGems.let_go(h, id), text("dropped", {"h": h.name, "name": GameItems.item_name(id)}))


## A find that does not fit is sold where it lies: the gold and the line to tell. {} when it fits.
static func sell_find(d: GameDynasty, id: String, find_text: String) -> String:
	var g := GameItems.sell_price(d, id)
	d.heir.gold += g
	return text("search_heavy", {"h": d.heir.name, "find": find_text, "gold": GameText.num(g)})


static func validate() -> Array:
	var bad: Array = []
	var dat: Dictionary = data()
	if dat.is_empty() or not dat.has("settings") or not dat.has("text"):
		return ["carry.json: needs settings and text"]
	for k in ["base_capacity", "per_strength", "potion_weight", "heavy_from", "heavy_pace", "over_pace", "over_full"]:
		if not dat["settings"].has(k) or float(dat["settings"][k]) < 0.0:
			bad.append("carry.json: settings.%s is missing or negative" % k)
	for k in ["too_heavy", "search_heavy", "dropped", "cannot_drop", "slow_heavy", "slow_over", "slow_short"]:
		if not dat["text"].has(k):
			bad.append("carry.json: text.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(dat["settings"]["base_capacity"]) <= 0.0:
		bad.append("carry.json: base_capacity must be above 0")
	var s: Dictionary = dat["settings"]
	if float(s["heavy_from"]) >= 1.0 or float(s["heavy_pace"]) < 1.0 or float(s["over_pace"]) < float(s["heavy_pace"]) or float(s["over_pace"]) > 3.0 or float(s["over_full"]) <= 1.0:
		bad.append("carry.json: heavy_from must be below 1, over_full above 1, and the paces must rise from 1 (heavy_pace, then over_pace) to at most 3")
	# everything the shops sell must be carriable by a fresh heir, or it could never be bought
	GameData.load_all()
	var heaviest := 0.0
	for id in GameData.items:
		heaviest = maxf(heaviest, GameItems.weight_of(str(id)))
	if heaviest > float(dat["settings"]["base_capacity"]):
		bad.append("carry.json: the heaviest item weighs %s, more than base_capacity" % heaviest)
	return bad
