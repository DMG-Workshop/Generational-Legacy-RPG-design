## Gems set in gear (data/items/gems.json, checked by tools/check_data.gd). A gem is a kind (ruby, quartz...) of one of five grades. Each kind
## has a bonus of its own and a better grade gives more; from Flawless up it gives a second one. A plain cut gem is the item of
## items.json (`cut_ruby`); the other grades are ids this file builds (`gem:ruby:4`), so a save holds nothing but the id. What is set is
## GameHeir.gems ({item id: [gem ids]}, saved only when there is any; two copies of one id share it, as with GameWear); it passes to the next
## heir with the gear, and when a piece is sold, dropped or broken up its gems go back in the pack. GameHeir.trait_total adds `bonus` for what is
## worn. A smith sets and takes out gems; a gem-cutter or jeweller (a shop with a service of kind `gems`) also cuts raw stones from the stores
## and joins three of one kind and grade into one of the next. The dice of cutting and finding are keyed on the seed, never the dynasty's.
class_name GameGems
extends RefCounted

const PATH := "res://data/items/gems.json"
const PREFIX := "gem:"
const COUNTER := "gems_cut"   # in GameDynasty.stores

static var _cache: Dictionary = {}
static var _built: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
		_built.clear()
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


# ---------------------------------------------------------------- what a gem is

static func kind(material: String) -> Dictionary:
	for k in data()["kinds"]:
		if str(k["material"]) == material:
			return k
	return {}


static func grade_def(grade: int) -> Dictionary:
	for g in data()["grades"]:
		if int(g["grade"]) == grade:
			return g
	return {}


static func top_grade() -> int:
	return int((data()["grades"] as Array).back()["grade"])


## The id of a kind's gem of a grade ("" for one there is not).
static func make_id(material: String, grade: int) -> String:
	var k := kind(material)
	if k.is_empty() or grade_def(grade).is_empty():
		return ""
	return str(k["item"]) if grade == int(setting("item_grade")) else "%s%s:%d" % [PREFIX, material, grade]


## {material, grade} of a gem's id, {} for anything else.
static func parse(id: String) -> Dictionary:
	if id.begins_with(PREFIX):
		var p := id.split(":")
		if p.size() == 3 and p[2].is_valid_int() and make_id(p[1], int(p[2])) == id:
			return {"material": p[1], "grade": int(p[2])}
		return {}
	for k in data()["kinds"]:
		if str(k["item"]) == id:
			return {"material": str(k["material"]), "grade": int(setting("item_grade"))}
	return {}


static func is_gem(id: String) -> bool:
	return not parse(id).is_empty()


## The item a `gem:` id builds, shaped like an entry of items.json; {} for one that is not well formed.
static func build(id: String) -> Dictionary:
	if _built.has(id):
		return _built[id]
	var p := parse(id)
	if p.is_empty():
		return {}
	var base: Dictionary = GameData.items.get(str(kind(p["material"])["item"]), {})
	var g := grade_def(p["grade"])
	var def := base.duplicate(true)
	var vals := {"grade": str(g["name"]), "kind": GameMaterials.name_of(p["material"])}
	def["id"] = id
	def["name"] = text("name", vals)
	def["description"] = text("desc", {"grade": str(vals["grade"]).to_lower(), "kind": str(vals["kind"]).to_lower()})
	def["price"] = maxi(1, int(round(float(base.get("price", 1)) * float(g["price"]))))
	def["rarity"] = str(g["rarity"])
	_built[id] = def
	return def


## What a gem gives, whole: [{stat, value}].
static func effects(id: String) -> Array:
	var p := parse(id)
	if p.is_empty():
		return []
	var k := kind(p["material"])
	var power := float(grade_def(p["grade"])["power"])
	var out: Array = [{"stat": str(k["main"]["stat"]), "value": snappedf(float(k["main"]["value"]) * power, 0.001)}]
	if int(p["grade"]) >= int(setting("extra_from")):
		out.append({"stat": str(k["extra"]["stat"]), "value": snappedf(float(k["extra"]["value"]) * power, 0.001)})
	return out


static func describe(id: String) -> String:
	return text("note", {"effects": GameItems.describe_effects(effects(id))})


# ---------------------------------------------------------------- what is set in a piece

## How many gems a piece can hold: by its slot and tier, one more for the rarest. 0 for what is not worn.
static func sockets(id: String) -> int:
	var def := GameItems.item_def(id)
	var row: Array = setting("sockets").get(str(def.get("slot", "")), [])
	if row.is_empty():
		return 0
	var n := int(row[clampi(int(def.get("tier", 1)), 1, row.size()) - 1])
	if str(def.get("rarity", "")) in setting("bonus_rarities"):
		n += 1
	return mini(n, int(setting("max_sockets")))


static func in_piece(h: GameHeir, id: String) -> Array:
	return h.gems.get(id, [])


static func empty(h: GameHeir, id: String) -> int:
	return maxi(0, sockets(id) - in_piece(h, id).size())


## Sum of one effect over the gems in what is worn. Of one kind the best counts whole and each further one less (`same_kind`).
static func bonus(h: GameHeir, stat: String) -> float:
	var kinds := {}
	for slot in h.equipment:
		for g in in_piece(h, str(h.equipment[slot])):
			var p := parse(str(g))
			if not p.is_empty():
				if not kinds.has(p["material"]):
					kinds[p["material"]] = []
				(kinds[p["material"]] as Array).append(p["grade"])
	var shares: Array = setting("same_kind")
	var total := 0.0
	for m in kinds:
		var grades: Array = kinds[m]
		grades.sort()
		grades.reverse()
		for i in grades.size():
			for e in effects(make_id(m, int(grades[i]))):
				if e["stat"] == stat:
					total += float(e["value"]) * float(shares[mini(i, shares.size() - 1)])
	return total


## "Gems: Fine Ruby (+8% spell power), 1 empty setting." for a piece the heir has, "" for what takes none.
static func line(h: GameHeir, id: String) -> String:
	if id == "" or sockets(id) == 0 or not GameWear._held(h, id):
		return ""
	var parts: Array = []
	for g in in_piece(h, id):
		parts.append(text("with", {"gem": GameItems.item_name(str(g)), "effects": GameItems.describe_effects(effects(str(g)))}))
	var left := empty(h, id)
	if left > 0:
		parts.append(text("empty_one" if left == 1 else "empty_many", {"n": left}))
	return text("line", {"list": GameMessages.text("life", "list_comma").join(parts)})


## The gear the heir has that takes gems, each once: what is worn, then the pack.
static func pieces(d: GameDynasty) -> Array:
	var out: Array = []
	for slot in GameItems.SLOTS:
		var id := GameItems.equipped(d.heir, slot)
		if id != "" and sockets(id) > 0:
			out.append(id)
	for id in d.heir.inventory:
		if str(id) not in out and sockets(str(id)) > 0:
			out.append(str(id))
	return out


## The gems in the pack, each once, best first.
static func carried(d: GameDynasty) -> Array:
	var out: Array = []
	for id in d.heir.inventory:
		if str(id) not in out and is_gem(str(id)):
			out.append(str(id))
	out.sort_custom(func(a, b):
		var ga := int(parse(a)["grade"])
		var gb := int(parse(b)["grade"])
		return a < b if ga == gb else ga > gb)
	return out


## The heir parted with a piece: with no copy left, its gems go back in the pack. The line to add, "" when there were none.
static func let_go(h: GameHeir, id: String) -> String:
	if not h.gems.has(id) or GameWear._held(h, id):
		return ""
	h.inventory.append_array(h.gems[id])
	h.gems.erase(id)
	return text("kept")


## The same for every piece that is gone in a way nobody told of.
static func prune(h: GameHeir) -> void:
	for id in h.gems.keys():
		let_go(h, str(id))


## A piece was stolen with what was in it.
static func lost(h: GameHeir, id: String) -> void:
	if h.gems.has(id) and not GameWear._held(h, id):
		h.gems.erase(id)


## A piece became another (an enchantment gave it a new id): its gems go with it, any the new one has no room for back to the pack.
static func rename(h: GameHeir, old_id: String, new_id: String) -> void:
	if old_id == new_id or not h.gems.has(old_id) or GameWear._held(h, old_id):
		return
	var all: Array = in_piece(h, new_id) + h.gems[old_id]
	h.gems.erase(old_id)
	var room := sockets(new_id)
	h.gems[new_id] = all.slice(0, room)
	h.inventory.append_array(all.slice(room))


# ---------------------------------------------------------------- the smith and the cutter

## Whether a shop's services hold gem work (cutting and joining as well as setting).
static func is_cutter(shop: String) -> bool:
	return GameShops.def(shop).get("services", []).any(func(s): return str(s.get("kind", "")) == "gems")


static func _shut(d: GameDynasty, shop: String, cutter: bool) -> String:
	if d.state != "life" or d.battle != null:
		return text("not_now")
	var smith: bool = shop in setting("set_at")
	if not smith and not is_cutter(shop):
		return text("no_smith")
	if cutter and not is_cutter(shop):
		return text("no_cutter")
	if smith:
		return "" if shop in GameItems.shops_here(d) else text("no_smith")
	if not d.world.has_service(shop):
		return text("no_smith")
	return "" if GameShops.is_open(d, shop) else GameShops.shut_line(d, shop)


## The gold a piece of gem work costs: `share` (a setting) of the gem's price here.
static func fee(d: GameDynasty, gem: String, share: String) -> int:
	return maxi(int(setting("min_fee")), int(round(float(GameItems.item_def(gem).get("price", 0)) * float(setting(share)) * GameItems.price_mult(d))))


static func _poor(d: GameDynasty, cost: int) -> String:
	return text("no_gold", {"gold": GameText.num(cost)}) if d.heir.gold < cost else ""


static func why_not_set(d: GameDynasty, shop: String, piece: String, gem: String) -> String:
	var why := _shut(d, shop, false)
	if why != "":
		return why
	if not is_gem(gem):
		return text("not_gem")
	for id in [piece, gem]:
		if not (GameItems.owns(d.heir, id) if id == piece else id in d.heir.inventory):
			return text("not_carried", {"h": d.heir.name, "item": GameItems.item_name(id)})
	if sockets(piece) == 0:
		return text("not_gear", {"item": GameItems.item_name(piece)})
	if empty(d.heir, piece) == 0:
		return text("full", {"item": GameItems.item_name(piece)})
	return _poor(d, fee(d, gem, "set_share"))


## Sets a gem of the pack in a piece. {ok, text}, as all the work below.
static func set_gem(d: GameDynasty, shop: String, piece: String, gem: String) -> Dictionary:
	var why := why_not_set(d, shop, piece, gem)
	if why != "":
		return {"ok": false, "text": why}
	var h := d.heir
	var cost := fee(d, gem, "set_share")
	var keep := GameItems._vitals(h)
	h.gold -= cost
	h.inventory.erase(gem)
	h.gems[piece] = in_piece(h, piece) + [gem]
	GameItems._restore_vitals(h, keep)
	return _done(d, "set", {"h": h.name, "gem": GameItems.item_name(gem), "item": GameItems.item_name(piece), "effects": GameItems.describe_effects(effects(gem)), "gold": GameText.num(cost)})


static func why_not_take(d: GameDynasty, shop: String, piece: String, gem: String) -> String:
	var why := _shut(d, shop, false)
	if why != "":
		return why
	if not GameItems.owns(d.heir, piece):
		return text("not_carried", {"h": d.heir.name, "item": GameItems.item_name(piece)})
	if gem not in in_piece(d.heir, piece):
		return text("not_set", {"item": GameItems.item_name(piece)})
	return _poor(d, fee(d, gem, "take_share"))


## Takes a gem out of a piece, whole, back to the pack.
static func take_out(d: GameDynasty, shop: String, piece: String, gem: String) -> Dictionary:
	var why := why_not_take(d, shop, piece, gem)
	if why != "":
		return {"ok": false, "text": why}
	var h := d.heir
	var cost := fee(d, gem, "take_share")
	var keep := GameItems._vitals(h)
	h.gold -= cost
	var left: Array = in_piece(h, piece).duplicate()
	left.erase(gem)
	if left.is_empty():
		h.gems.erase(piece)
	else:
		h.gems[piece] = left
	h.inventory.append(gem)
	GameItems._restore_vitals(h, keep)
	return _done(d, "taken", {"h": h.name, "gem": GameItems.item_name(gem), "item": GameItems.item_name(piece), "gold": GameText.num(cost)})


## The raw stones in the stores that can be cut.
static func raw(d: GameDynasty) -> Array:
	return data()["kinds"].map(func(k): return str(k["material"])).filter(func(m): return GameCraft.have(d, m) > 0)


static func cut_fee(d: GameDynasty, material: String) -> int:
	return fee(d, str(kind(material).get("item", "")), "cut_share")


static func why_not_cut(d: GameDynasty, shop: String, material: String) -> String:
	var why := _shut(d, shop, true)
	if why != "":
		return why
	if kind(material).is_empty():
		return text("not_gem")
	if GameCraft.have(d, material) < 1:
		return text("no_stone", {"kind": GameMaterials.name_of(material).to_lower()})
	return _poor(d, cut_fee(d, material))


## Cuts one raw stone: the grade is a die keyed on the seed, the kind and how many the family has had cut.
static func cut(d: GameDynasty, shop: String, material: String) -> Dictionary:
	var why := why_not_cut(d, shop, material)
	if why != "":
		return {"ok": false, "text": why}
	var cost := cut_fee(d, material)
	var n := int(d.stores.get(COUNTER, 0))
	GameCraft.add_material(d, material, -1)
	d.stores[COUNTER] = n + 1
	d.heir.gold -= cost
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "gem_cut", material, n])
	var gem := make_id(material, _roll_grade(r, "cut"))
	d.heir.inventory.append(gem)
	return _done(d, "cut", {"h": d.heir.name, "kind": GameMaterials.name_of(material).to_lower(), "gem": GameItems.item_name(gem), "gold": GameText.num(cost)}, gem)


## The gem that joining gems of this id makes, "" at the best grade.
static func next_id(gem: String) -> String:
	var p := parse(gem)
	return "" if p.is_empty() else make_id(p["material"], int(p["grade"]) + 1)


static func why_not_combine(d: GameDynasty, shop: String, gem: String) -> String:
	var why := _shut(d, shop, true)
	if why != "":
		return why
	if not is_gem(gem):
		return text("not_gem")
	if next_id(gem) == "":
		return text("best")
	if d.heir.inventory.count(gem) < int(setting("combine")):
		return text("too_few", {"n": int(setting("combine"))})
	return _poor(d, fee(d, next_id(gem), "combine_share"))


## Joins `combine` gems of one kind and grade into one of the next. No die.
static func combine(d: GameDynasty, shop: String, gem: String) -> Dictionary:
	var why := why_not_combine(d, shop, gem)
	if why != "":
		return {"ok": false, "text": why}
	var made := next_id(gem)
	var cost := fee(d, made, "combine_share")
	d.heir.gold -= cost
	for i in int(setting("combine")):
		d.heir.inventory.erase(gem)
	d.heir.inventory.append(made)
	return _done(d, "combined", {"n": int(setting("combine")), "h": d.heir.name, "gem": GameItems.item_name(made), "gold": GameText.num(cost)}, made)


static func _done(d: GameDynasty, key: String, vals: Dictionary, gem: String = "") -> Dictionary:
	var said := text(key, vals)
	d._say(said)
	return {"ok": true, "text": said, "gem": gem}


# ---------------------------------------------------------------- finding them

## A grade by the weights of a column of `grades`.
static func _roll_grade(r: RandomNumberGenerator, column: String) -> int:
	var rows: Array = data()["grades"].map(func(g): return {"id": int(g["grade"]), "weight": float(g[column])}).filter(func(g): return g["weight"] > 0.0)
	return int(GameLoot.pick_weighted(r, rows)["id"])


static func _roll(r: RandomNumberGenerator, column: String) -> String:
	return make_id(str(GameLoot.pick_weighted(r, data()["kinds"])["material"]), _roll_grade(r, column))


## What the screens' search of the dead adds (GameLoot.search_dead): now and then a gem, one die a foe.
static func after_search(d: GameDynasty, foes: Array) -> Array:
	var out: Array = []
	if d.state != "life":
		return out
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "gems", d.total_hunts])
	var chance := float(setting("find_chance")) * GameSubclass.perk(d.heir, "drop_mult")
	for f in foes:
		var hit := r.randf() < chance
		var gem_seed := r.randi()
		if hit:
			var gr := RandomNumberGenerator.new()
			gr.seed = gem_seed
			out.append(_find(d, _roll(gr, "find"), "found"))
	return out


## A slain legend's gem, beside the piece it leaves (GameLoot.after_legend asks once a legend).
static func after_legend(d: GameDynasty, legend: String) -> String:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "gem_legend", legend])
	return _find(d, _roll(r, "legend"), "legend")


static func _find(d: GameDynasty, gem: String, key: String) -> String:
	d.heir.inventory.append(gem)   # (a gem weighs next to nothing: it always fits)
	var said := text(key, {"h": d.heir.name, "gem": GameItems.item_name(gem)})
	d._say(said)
	return said


# ---------------------------------------------------------------- saves and checks

static func to_dict(h: GameHeir) -> Dictionary:
	var out := {}
	var ids := h.gems.keys()
	ids.sort()
	for id in ids:
		out[id] = (h.gems[id] as Array).duplicate()
	return out


## Saved gems made safe: only gems the game knows, in gear that takes them, no more than it holds.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	var saved := GameLoad.dict(v)
	for id in saved:
		var gems: Array = GameLoad.strs(saved[id]).filter(func(g): return is_gem(str(g))).slice(0, sockets(str(id)))
		if not gems.is_empty():
			out[str(id)] = gems
	return out


static func validate() -> Array:
	var bad: Array = []
	GameData.load_all()
	var dat := data()
	for k in ["settings", "grades", "kinds", "text"]:
		if not dat.has(k):
			return ["gems.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["item_grade", "extra_from", "max_sockets", "combine", "find_chance", "min_fee", "set_share", "take_share", "combine_share", "cut_share", "spare_hit_to_crit"]:
		if not GameLoad.is_num(s.get(k)) or float(s[k]) < 0.0:
			bad.append("gems.json: settings.%s must be a number, 0 or more" % k)
	for k in ["same_kind", "bonus_rarities", "set_at"]:
		if typeof(s.get(k)) != TYPE_ARRAY or (s[k] as Array).is_empty():
			bad.append("gems.json: settings.%s must be a list" % k)
	if typeof(s.get("sockets")) != TYPE_DICTIONARY:
		bad.append("gems.json: settings.sockets is missing")
	if not bad.is_empty():
		return bad
	if float(s["find_chance"]) > 1.0 or int(s["combine"]) < 2:
		bad.append("gems.json: find_chance is at most 1 and combine at least 2")
	var last := 1.0
	for x in s["same_kind"]:
		if float(x) > last or float(x) <= 0.0:
			bad.append("gems.json: same_kind must fall from 1 and stay above 0")
		last = float(x)
	for slot in GameItems.SLOTS:
		var row: Array = s["sockets"].get(slot, [])
		if row.is_empty() or row.any(func(n): return int(n) < 0 or int(n) > int(s["max_sockets"])):
			bad.append("gems.json: sockets.%s must list 0 to max_sockets for each tier" % slot)
	var n := 0
	var power := 0.0
	for g in dat["grades"]:
		n += 1
		if int(g.get("grade", 0)) != n or str(g.get("name", "")) == "" or float(g.get("power", 0)) <= power or not GameLoot.data()["_rarity"].has(str(g.get("rarity", ""))):
			bad.append("gems.json: grade %d must be numbered in order, with a name, a known rarity and more power than the last" % n)
		power = float(g.get("power", 0))
		for k in ["price", "cut", "find", "legend"]:
			if not GameLoad.is_num(g.get(k)) or float(g[k]) < 0.0:
				bad.append("gems.json: grade %d needs %s, 0 or more" % [n, k])
	if grade_def(int(s["item_grade"])).is_empty():
		bad.append("gems.json: item_grade is no grade")
	for col in ["cut", "find", "legend"]:
		if not dat["grades"].any(func(g): return float(g.get(col, 0)) > 0.0):
			bad.append("gems.json: no grade has a weight for %s" % col)
	var mains := {}
	for k in dat["kinds"]:
		var m := str(k.get("material", ""))
		var it: Dictionary = GameData.items.get(str(k.get("item", "")), {})
		if not GameMaterials.has(m) or str(it.get("material", "")) != m or str(it.get("kind", "")) != "gem":
			bad.append("gems.json: '%s' needs a known material and the cut gem of items.json made of it" % m)
		if float(k.get("weight", 0)) <= 0.0 or str(k.get("use", "")) == "":
			bad.append("gems.json: '%s' needs a weight above 0 and a use" % m)
		for e in ["main", "extra"]:
			if typeof(k.get(e)) != TYPE_DICTIONARY or not GameItems._effect_labels().has(str(k[e].get("stat", ""))) or float(k[e].get("value", 0)) <= 0.0:
				bad.append("gems.json: %s of '%s' needs a stat with a label in items.json and a value above 0" % [e, m])
		var main := str(k.get("main", {}).get("stat", ""))
		if mains.has(main):
			bad.append("gems.json: '%s' and '%s' give the same thing" % [mains[main], m])
		mains[main] = m
	for id in GameData.items:   # every cut gem of the list is a kind of its own
		if str(GameData.items[id].get("kind", "")) == "gem" and not dat["kinds"].any(func(k): return str(k.get("item", "")) == str(id)):
			bad.append("gems.json: the gem '%s' of items.json is no kind" % id)
	for k in ["name", "desc", "note", "head", "about", "no_gear", "no_gems", "line", "empty_one", "empty_many", "with", "worn", "carried", "cut_head", "cut_note", "combine_head", "combine_note", "btn_choose", "btn_chosen", "btn_set", "btn_take", "btn_cut", "btn_combine", "set", "taken", "cut", "combined", "found", "legend", "kept", "not_now", "no_smith", "no_cutter", "not_gem", "not_carried", "not_gear", "full", "not_set", "no_stone", "too_few", "best", "no_gold"]:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("gems.json: text.%s is missing" % k)
	if not GameShops.data()["shops"].any(func(sh): return is_cutter(str(sh["id"]))):
		bad.append("shops.json: no shop has a gems service")
	return bad
