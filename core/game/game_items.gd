## Items, equipment, town shops and the temple. Item effects use the same stat names as trait
## effects and are added into GameHeir.trait_total, so equipped gear works everywhere a trait does.
## Shop actions take no time. Each returns a message for the journal; the caller records it.
class_name GameItems
extends RefCounted

const SLOTS := ["weapon", "armor", "trinket"]
const SHOPS := ["forge", "store", "temple", "black_market"]
const SHELF := ["weapon", "armor", "trinket", "remedy", "toxin", "vial"]   # display order of kinds
const ITEMS_PATH := "res://data/items/items.json"

static var _labels: Dictionary = {}
static var _labels_loaded := false


static func item_def(id: String) -> Dictionary:
	GameData.load_all()
	if "#" in id:   # a bag the heir owns (`satchel#2`) is what its base item is
		id = id.get_slice("#", 0)
	if GameLoot.is_generated(id):
		return GameLoot.build(id)
	if id.begins_with(GameGems.PREFIX):
		return GameGems.build(id)
	if GameRelics.is_relic(id):
		return GameRelics.build(id)
	return GameData.items.get(id, {})


static func item_name(id: String) -> String:
	return str(item_def(id).get("name", id))


static func slot_of(id: String) -> String:
	return str(item_def(id).get("slot", ""))


## Gear goes by its slot; everything else by its kind (remedy, toxin, vial).
static func kind_of(id: String) -> String:
	var slot := slot_of(id)
	return slot if slot != "" else str(item_def(id).get("kind", ""))


## How many of a consumable the pack can hold (0: one of a kind, like gear).
static func stack_max(id: String) -> int:
	return int(item_def(id).get("stack", 0))


## The material an item is made of (an id from data/items/materials.json), "" for an unknown item.
static func material_of(id: String) -> String:
	return str(item_def(id).get("material", ""))


## How much an item weighs, 0 for an unknown item (the material list's weight_mult is for building new ones).
static func weight_of(id: String) -> float:
	return float(item_def(id).get("weight", 0.0))


## An item's tags: its material's, its slot or kind, and any of its own. Empty for an unknown item.
static func tags_of(id: String) -> Array:
	var def := item_def(id)
	if def.is_empty():
		return []
	var out: Array = GameMaterials.tags_of(material_of(id)).duplicate()
	var k := kind_of(id)
	if k != "" and k not in out:
		out.append(k)
	for t in def.get("tags", []):
		if str(t) not in out:
			out.append(str(t))
	return out


static func has_tag(id: String, tag: String) -> bool:
	return tag in tags_of(id)


static func count(h: GameHeir, id: String) -> int:
	return h.inventory.count(id) + h.equipment.values().count(id)


# ---------------------------------------------------------------- describing effects

static func _effect_labels() -> Dictionary:
	if not _labels_loaded:
		var raw = GameData.load_json(ITEMS_PATH)
		_labels = raw.get("effect_labels", {}) if typeof(raw) == TYPE_DICTIONARY else {}
		_labels_loaded = true
	return _labels


## "+10% damage" for one effect. Values are fractions (0.1 = 10%).
static func effect_text(stat: String, value: float) -> String:
	var pct := value * 100.0
	var num: String = ("%d" % int(round(absf(pct)))) if is_equal_approx(pct, round(pct)) else ("%.1f" % absf(pct))
	var label: String = str(_effect_labels().get(stat, stat.replace("_", " ")))
	return GameMessages.text("life", "effect_text", {"sign": "-" if pct < 0.0 else "+", "num": num, "label": label})


## Short text for a list of effects: "+10% damage, +3% crit".
static func describe_effects(effects: Array) -> String:
	var parts: Array = []
	for e in effects:
		parts.append(effect_text(str(e["stat"]), float(e["value"])))
	return GameMessages.text("life", "list_comma").join(parts) if not parts.is_empty() else GameMessages.text("life", "no_effect")


## Short effects text for an item, for shop rows and reward messages; consumables have a note.
static func describe(id: String) -> String:
	if GameGems.is_gem(id):
		return GameGems.describe(id)
	var it := item_def(id)
	if (it.get("effects", []) as Array).is_empty() and it.has("note"):
		return str(it["note"])
	return describe_effects(it.get("effects", []))


## "Steel Sword (+20% damage)": an item's name with what it does.
static func name_with_effects(id: String) -> String:
	return GameMessages.text("life", "item_with_detail", {"name": item_name(id), "detail": describe(id)})


# ---------------------------------------------------------------- shops

static func shop_tier(d: GameDynasty) -> int:
	return int(d.world.here().get("shop_tier", 0))


## The shop services in this town, in display order.
static func shops_here(d: GameDynasty) -> Array:
	if GameWorks.closed_line(d) != "":   # (a town of the house's held by another: every shutter is down)
		return []
	return SHOPS.filter(func(s): return d.world.has_service(s))


## Item ids one shop here sells: its own wares up to the town's tier. Unique items are never sold.
static func stock(d: GameDynasty, service: String) -> Array:
	GameData.load_all()
	if not d.world.has_service(service):
		return []
	var tier := shop_tier(d)
	var out: Array = []
	for id in GameData.items:
		var it: Dictionary = GameData.items[id]
		if it.get("shop", "") == service and not it.get("unique", false) and int(it.get("tier", 1)) <= tier:
			out.append(id)
	out.sort_custom(func(a, b): return _shelf_order(a, b))
	return out


static func _shelf_order(a: String, b: String) -> bool:
	var da := item_def(a)
	var db := item_def(b)
	var sa := SHELF.find(kind_of(a))
	var sb := SHELF.find(kind_of(b))
	if sa != sb:
		return sa < sb
	if int(da.get("tier", 1)) != int(db.get("tier", 1)):
		return int(da.get("tier", 1)) < int(db.get("tier", 1))
	return float(da.get("price", 0)) < float(db.get("price", 0))


static func sold_here(d: GameDynasty, id: String) -> bool:
	for s in shops_here(d):
		if id in stock(d, s):
			return true
	return false


## The heir's haggling, capped both ways: charm lowers prices, a wary welcome (orcs) raises them.
static func persuasion(d: GameDynasty) -> float:
	var cap := float(GameData.bal("shop_persuasion_cap"))
	return clampf(d.heir.trait_total("persuasion") + GameTitles.perk(d, "persuasion") + GameHeirlooms.effect(d, "persuasion"), -cap, cap)


## Shop price multiplier: generation scaling, the heir's persuasion, the house's infamy.
static func price_mult(d: GameDynasty) -> float:
	return GameData.enemy_scale(d.gen) * (1.0 + d.echo_total("infamy")) * (1.0 - persuasion(d)) * GameWorldEvents.mult(d, "price_mult") * GameFactions.town_mult(d, "price") * GameSubclass.perk(d.heir, "buy_mult") * GameUndeadWelcome.price_mult(d) * GameTownMemory.price_mult(d)


static func price(d: GameDynasty, id: String) -> int:
	var best := func(): return GameShops.best_price(d, id)
	return GameFarmland.price(d, GameFarmland.grown_by(id), GameKingdom.fair_price(d, maxi(1, int(round(float(item_def(id).get("price", 0)) * price_mult(d)))), best), best)


## What a merchant pays for an item: a fraction of its value, less for an infamous house.
static func sell_price(d: GameDynasty, id: String) -> int:
	var v := float(item_def(id).get("price", 0)) * GameData.enemy_scale(d.gen) * float(GameData.bal("sell_fraction")) * GameSubclass.perk(d.heir, "sell_mult")
	return maxi(1, int(round(v / (1.0 + d.echo_total("infamy")))))


static func equipped(h: GameHeir, slot: String) -> String:
	return str(h.equipment.get(slot, ""))


static func owns(h: GameHeir, id: String) -> bool:
	return id in h.inventory or id in h.equipment.values()


static func buy(d: GameDynasty, id: String) -> String:
	var h := d.heir
	if item_def(id).is_empty():
		return GameMessages.text("life", "no_such_item")
	var iname := item_name(id)
	if not sold_here(d, id):
		return GameMessages.text("life", "sells_none", {"place": d.world.here()["name"], "item": iname})
	if stack_max(id) > 0 and count(h, id) >= stack_max(id):
		return GameMessages.text("life", "cannot_carry_more", {"name": h.name, "max": int(stack_max(id)), "item": iname})
	if stack_max(id) <= 0 and owns(h, id):
		return GameMessages.text("life", "already_has", {"name": h.name, "item": iname})
	var cost := price(d, id)
	if h.gold < cost:
		return GameMessages.text("life", "not_enough_gold_for", {"item": iname, "needed": GameText.num(cost)})
	if not GameCarry.can_carry(h, id):
		return GameCarry.why_not(h, id)
	h.gold -= cost
	GameWear.forget(h, id)   # a new one is new
	h.inventory.append(id)
	GameDisease.on_buy(d, id)
	if slot_of(id) in SLOTS and equipped(h, slot_of(id)) == "":
		_wear(h, id)
		return _with(GameDisease.on_wear(d, id), GameMessages.text("life", "buys_wears", {"name": h.name, "item": iname, "price": GameText.num(cost)}))
	return GameMessages.text("life", "buys_pack", {"name": h.name, "item": iname, "price": GameText.num(cost)})


static func _with(extra: String, msg: String) -> String:
	return msg if extra == "" else GameMessages.text("life", "joined", {"first": msg, "second": extra})


## Wear an item from the pack; whatever was in that slot goes back in the pack.
static func equip(d: GameDynasty, id: String) -> String:
	var h := d.heir
	if id not in h.inventory:
		return GameMessages.text("life", "not_in_pack", {"item": item_name(id)})
	if slot_of(id) not in SLOTS:
		return GameMessages.text("life", "cannot_be_worn", {"item": item_name(id)})
	var old := _wear(h, id)
	var sick := GameDisease.on_wear(d, id)
	if old != "":
		return _with(sick, GameMessages.text("life", "takes_up_packs", {"name": h.name, "item": item_name(id), "old": item_name(old)}))
	return _with(sick, GameMessages.text("life", "takes_up", {"name": h.name, "item": item_name(id)}))


static func unequip(d: GameDynasty, slot: String) -> String:
	var h := d.heir
	var id := equipped(h, slot)
	if id == "":
		return GameMessages.text("life", "nothing_worn")
	var keep := _vitals(h)
	h.equipment[slot] = ""
	h.inventory.append(id)
	_restore_vitals(h, keep)
	return GameMessages.text("life", "packs_away", {"name": h.name, "item": item_name(id)})


static func sell(d: GameDynasty, id: String) -> String:
	var h := d.heir
	if shops_here(d).is_empty():
		return GameMessages.text("life", "buys_gear_none", {"place": d.world.here()["name"]})
	if id not in h.inventory:
		return GameMessages.text("life", "not_in_pack", {"item": item_name(id)})
	var held := GameBags.why_not_let_go(h, id)
	if held != "":
		return held   # a bag is not sold with things in it
	var gold := sell_price(d, id)
	h.inventory.erase(id)
	if not owns(h, id):
		h.tainted_gear.erase(id)
	GameWear.forget(h, id)
	h.gold += gold
	return _with(GameGems.let_go(h, id), GameMessages.text("life", "sells", {"name": h.name, "item": item_name(id), "price": GameText.num(gold)}))


## Moves `id` from the pack into its slot. Returns the item it replaced ("" if none).
static func _wear(h: GameHeir, id: String) -> String:
	var slot := slot_of(id)
	var old := equipped(h, slot)
	var keep := _vitals(h)
	h.inventory.erase(id)
	if old != "":
		h.inventory.append(old)
	h.equipment[slot] = id
	_restore_vitals(h, keep)
	return old


## Changing gear changes max HP/MP; the heir keeps the same share of each, not the same number.
static func _vitals(h: GameHeir) -> Array:
	var hp_frac := float(h.hp) / float(maxi(1, h.max_hp()))
	var mp_frac := float(h.mp) / float(h.max_mp()) if h.max_mp() > 0 else 1.0
	return [hp_frac, mp_frac, h.hp > 0]


static func _restore_vitals(h: GameHeir, keep: Array) -> void:
	h.hp = clampi(int(round(float(keep[0]) * float(h.max_hp()))), 1 if keep[2] else 0, h.max_hp())
	h.mp = clampi(int(round(float(keep[1]) * float(h.max_mp()))), 0, h.max_mp())


# ---------------------------------------------------------------- temple

static func is_curse(id: String) -> bool:
	return GameData.trait_def(id).get("category", "") == "curse" or id in GameData.bal("cleansable_traits")


## Curses the temple can lift: expressed ones first, then those carried dormant.
static func curses_on(h: GameHeir) -> Array:
	var out: Array = []
	for t in h.traits + h.dormant:
		if is_curse(t) and t not in out:
			out.append(t)
	return out


## Times the living heir has used a temple service ("cleanse" or "prayer"). The count is kept on
## the dynasty for the current heir only, so a new heir starts at zero.
static func temple_uses(d: GameDynasty, kind: String) -> int:
	if int(d.shop_state.get("heir", -1)) != d.heir.id:
		return 0
	return int(d.shop_state.get(kind, 0))


static func _count_use(d: GameDynasty, kind: String) -> void:
	var n := temple_uses(d, kind) + 1
	if int(d.shop_state.get("heir", -1)) != d.heir.id:
		d.shop_state = {"heir": d.heir.id}
	d.shop_state[kind] = n


static func cleanse_price(d: GameDynasty) -> int:
	var p := float(GameData.bal("cleanse_cost")) * price_mult(d) * pow(float(GameData.bal("cleanse_cost_growth")), temple_uses(d, "cleanse"))
	return maxi(1, int(round(p)))


## `mult` is the share of it the family's own shrine asks (GameRooms).
static func prayer_price(d: GameDynasty, mult: float = 1.0) -> int:
	var p := float(GameData.bal("prayer_cost")) * mult * price_mult(d) * pow(float(GameData.bal("prayer_cost_growth")), temple_uses(d, "prayer"))
	return maxi(1, int(round(p)))


## Life milestones the heir has yet to face. Fate Value is only rolled against these.
static func trials_left(h: GameHeir) -> int:
	var n := 0
	for m in GameFate.MILESTONE_IDS:
		if m not in h.milestones_done:
			n += 1
	return n


static func can_pray(d: GameDynasty) -> bool:
	return trials_left(d.heir) > 0 and d.heir.fate_value > float(GameData.bal("fate_min")) + 0.00005


## Lift a curse from the heir entirely: it is neither expressed nor carried to children born later.
static func cleanse(d: GameDynasty, trait_id: String) -> String:
	var h := d.heir
	if not d.world.has_service("temple"):
		return GameMessages.text("life", "no_temple", {"place": d.world.here()["name"]})
	if trait_id not in curses_on(h):
		return "%s carries no %s to lift." % [h.name, GameData.trait_name(trait_id)]
	var cost := cleanse_price(d)
	if h.gold < cost:
		return "The priests ask %s gold to lift %s." % [GameText.num(cost), GameData.trait_name(trait_id)]
	h.gold -= cost
	h.traits.erase(trait_id)
	h.dormant.erase(trait_id)
	h.refresh_derived()
	_count_use(d, "cleanse")
	return "The priests of %s lift %s from %s for %s gold. No child born after this will carry it." % [d.world.here()["name"], GameData.trait_name(trait_id), h.name, GameText.num(cost)]


## Why the heir cannot pray, or "" when they can. `own` above 0 is the family's own shrine (GameRooms), which needs no temple and asks that share of its price.
static func pray_error(d: GameDynasty, own: float = 0.0) -> String:
	var h := d.heir
	if own <= 0.0 and not d.world.has_service("temple"):
		return GameMessages.text("life", "no_temple", {"place": d.world.here()["name"]})
	if trials_left(h) == 0:
		return GameMessages.text("life", "trials_done", {"name": h.name})
	if not can_pray(d):
		return GameMessages.text("life", "fate_light", {"name": h.name})
	var cost := prayer_price(d, own if own > 0.0 else 1.0)
	if h.gold < cost:
		return GameMessages.text("life", "offering_needed", {"price": GameText.num(cost)})
	return ""


## Prayer lowers the heir's Fate Value, never below the floor. `own` as in `pray_error`.
static func pray(d: GameDynasty, own: float = 0.0) -> String:
	var why := pray_error(d, own)
	if why != "":
		return why
	var h := d.heir
	var cost := prayer_price(d, own if own > 0.0 else 1.0)
	h.gold -= cost
	var before := h.fate_value
	h.fate_value = snappedf(maxf(float(GameData.bal("fate_min")), h.fate_value - float(GameData.bal("prayer_fate_drop"))), GameFate.STEP)
	_count_use(d, "prayer")
	return GameMessages.text("life", "vigil_home" if own > 0.0 else "vigil", {"name": h.name, "price": GameText.num(cost), "before": int(int(round(before * 100.0))), "after": int(int(round(h.fate_value * 100.0)))})


# ---------------------------------------------------------------- autopilot

## The weapon kinds a class (or either parent of a hybrid) is drawn to: its favored_weapon.
static func favored_weapons(class_id: String) -> Array:
	var c: Dictionary = GameData.classes.get(class_id, {})
	var out: Array = []
	if c.has("favored_weapon"):
		out.append(str(c["favored_weapon"]))
	for p in c.get("parents", []):
		out.append_array(favored_weapons(str(p)))
	return out


## "melee" or "magic": whichever the heir hits harder with.
static func fighting_style(h: GameHeir) -> String:
	return "magic" if h.magic_power() > h.attack_power() else "melee"


## How much an item helps a fighter of `style` (bot_gear_weights in balance.json). "" scores 0.
## A weapon of the kind the class's own feats ask for (classes.json favored_weapon, or a parent's)
## earns bot_favored_weapon_bonus on top, so a ranger takes up a bow and keeps its bow feats.
static func gear_score(id: String, style: String, h: GameHeir = null) -> float:
	if id == "":
		return 0.0
	var weights: Dictionary = GameData.bal("bot_gear_weights").get(style, {})
	var s := 0.0
	if h != null and slot_of(id) == "weapon" and GameFeats.weapon_kind(id) != "" and GameFeats.weapon_kind(id) in favored_weapons(h.class_id):
		s += float(GameData.bal("bot_favored_weapon_bonus"))
	for e in item_def(id).get("effects", []):
		s += float(e["value"]) * float(weights.get(e["stat"], 0.0))
	if h != null and h.gems.has(id):   # what is set in it counts too
		for g in h.gems[id]:
			for e in GameGems.effects(str(g)):
				s += float(e["value"]) * float(weights.get(e["stat"], 0.0))
	return s


static func bot_reserve(d: GameDynasty) -> int:
	return d.potion_price() * int(GameData.bal("bot_gold_reserve_potions"))


## Town errands the autopilot runs between actions (no time passes): wear the best gear carried,
## buy clear upgrades without touching the potion reserve, sell what was outgrown, and visit the
## temple to lift a curse or ease a heavy fate when gold allows. Sickness is treated first, and
## black-market bargains are never bought or worn.
static func bot_tick(d: GameDynasty) -> void:
	if d.state != "life" or d.battle != null:
		return
	var h := d.heir
	GameDisease.bot_tick(d)
	GameWear.bot_tick(d)
	var style := fighting_style(h)
	var margin := float(GameData.bal("bot_upgrade_margin"))
	var displaced: Array = []   # gear the bot itself replaced; anything else in the pack is left alone
	for slot in SLOTS:
		var best := ""
		var best_score := gear_score(equipped(h, slot), style, h) + margin
		for id in h.inventory:
			if slot_of(id) == slot and not GameDisease.is_bargain(id) and gear_score(id, style, h) > best_score:
				best = id
				best_score = gear_score(id, style, h)
		if best != "":
			displaced.append(equipped(h, slot))
			d._say(equip(d, best))
	if shops_here(d).is_empty():
		return
	var reserve := bot_reserve(d)
	var wares: Array = []
	for s in shops_here(d):
		wares.append_array(stock(d, s))
	for slot in SLOTS:
		var best := ""
		var best_score := gear_score(equipped(h, slot), style, h) + margin
		for id in wares:
			if slot_of(id) != slot or owns(h, id) or GameDisease.is_bargain(id):
				continue
			var sc := gear_score(id, style, h)
			if sc > best_score and h.gold - price(d, id) >= reserve:
				best = id
				best_score = sc
		if best != "":
			d._say(buy(d, best))
			if equipped(h, slot) != best:
				displaced.append(equipped(h, slot))
				d._say(equip(d, best))
	for id in displaced:
		if id != "" and id in h.inventory and not item_def(id).get("unique", false):
			d._say(sell(d, id))
	if not d.world.has_service("temple"):
		return
	var worst := ""
	for t in h.traits:
		if is_curse(t) and (worst == "" or float(GameData.trait_def(t).get("fate_modifier", 0.0)) > float(GameData.trait_def(worst).get("fate_modifier", 0.0))):
			worst = t
	if worst != "" and h.gold - cleanse_price(d) >= reserve:
		d._say(cleanse(d, worst))
	var before_elder := "elder_years" not in h.milestones_done
	if before_elder and h.fate_value >= float(GameData.bal("bot_pray_fate")) and can_pray(d) and h.gold - prayer_price(d) >= reserve * 2:
		d._say(pray(d))
