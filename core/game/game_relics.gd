## The one-of-a-kind treasures of the far dungeons (data/items/relics.json, checked by `validate`, tools/check_data.gd). There is no list of them:
## one is built from its own id, `relic:<form>:<material>:<first>+<last>:<trait>:<place first>+<place last>:<tier>`, out of GameLoot's forms, the
## materials, and the words and traits of the data, shaped like a unique of items.json; so a save holds nothing but the id, and everything that
## knows items (wearing, selling, mending, gems, the next heir's inheritance) works. `make` says which one a dungeon of the far world holds, from the
## seed and the place alone; its tier is the world's when it is taken. It is never better than the named unique things of that tier (`budget`,
## `most`: `problems` holds them to it). Where one lies and that it is taken once is GameFarFinds'. No die of the dynasty's is drawn.
## Run: godot --headless --path . -s res://tests/test_game_far_finds.gd
class_name GameRelics
extends RefCounted

const PATH := "res://data/items/relics.json"
const PREFIX := "relic:"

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


static func is_relic(id: String) -> bool:
	return id.begins_with(PREFIX)


static func _trait_def(id: String) -> Dictionary:
	for t in data()["traits"]:
		if str(t["id"]) == id:
			return t
	return {}


## The treasure of a far dungeon (GameFarDungeons.of's spec) at a tier: its id.
static func make(seed_value: int, spec: Dictionary, tier: int) -> String:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, "relic", str(spec["id"])])
	var dat := data()
	var traits: Array = dat["traits"].filter(func(t): return str(spec["like"]) in t["like"])
	var tr := str(traits[r.randi() % traits.size()]["id"])
	var forms: Dictionary = GameLoot.data()["_form"]
	var slot: String = ["weapon", "armor", "trinket"][r.randi() % 3]
	var mine: Array = dat["forms"].filter(func(f): return str(forms[f]["slot"]) == slot and not _materials(str(f), tier).is_empty())
	var form := str(mine[r.randi() % mine.size()])
	var mats := _materials(form, tier)
	var material := str(mats[r.randi() % mats.size()])
	var first := str(dat["first"][r.randi() % dat["first"].size()])
	var ends: Array = dat["last"][slot].filter(func(x): return not first.ends_with(str(x).left(1)))   # (no Boneedge)
	var last := str(ends[r.randi() % ends.size()])
	var words := str(spec["name"]).split(" ")
	return ":".join([PREFIX.trim_suffix(":"), form, material, "%s+%s" % [first, last], tr, "%s+%s" % [words[0], words[words.size() - 1]], str(tier)])


## What a form can be made of for a tier: the best stuff there is up to it.
static func _materials(form: String, tier: int) -> Array:
	var f: Dictionary = GameLoot.data()["_form"][form]
	for t in range(tier, 0, -1):
		var out := GameLoot.materials_at(f, t).filter(func(m): return str(m) not in setting("never_of"))
		if not out.is_empty():
			return out
	return []


## The parts of a treasure's id, {} when this game's data cannot build it.
static func parse(id: String) -> Dictionary:
	var p := id.split(":")
	if not is_relic(id) or p.size() != 7 or not p[6].is_valid_int():
		return {}
	var dat := data()
	var form: Dictionary = GameLoot.data()["_form"].get(p[1], {})
	var tier := int(p[6])
	var word := p[3].split("+")
	var place := p[5].split("+")
	var names: Dictionary = GameFarPlaces.data()["names"]
	if form.is_empty() or p[1] not in dat["forms"] or str(tier) != p[6] or tier < 1 or tier > GameLoot.top_tier() or p[2] not in _materials(p[1], tier) or word.size() != 2 or place.size() != 2:
		return {}
	if word[0] not in dat["first"] or word[1] not in dat["last"][str(form["slot"])] or _trait_def(p[4]).is_empty() or place[0] not in names["dungeon_first"] or place[1] not in names["dungeon_last"]:
		return {}
	return {"form": p[1], "slot": str(form["slot"]), "material": p[2], "word": word[0] + word[1], "trait": p[4], "place": "%s %s" % [place[0], place[1]], "tier": tier}


## The item an id builds, shaped like a unique of items.json; {} for one that is not well formed.
static func build(id: String) -> Dictionary:
	if _built.has(id):
		return _built[id]
	var p := parse(id)
	if p.is_empty():
		return {}
	if _built.size() > 1000:
		_built.clear()
	var form: Dictionary = GameLoot.data()["_form"][p["form"]]
	var tr := _trait_def(p["trait"])
	var tier: int = p["tier"]
	_built[id] = {
		"id": id, "name": text("name", {"word": p["word"], "form": form["name"], "trait": tr["name"]}), "slot": p["slot"], "tier": tier, "material": p["material"],
		"weight": maxf(0.01, snappedf(float(form["weight"]) * float(GameMaterials.get_material(p["material"]).get("weight_mult", 1.0)), 0.01)), "shop": "",
		"price": int(setting("price")[tier - 1]), "description": text("description", {"place": p["place"], "story": tr["story"]}),
		"effects": _effects(form, tr, p["slot"], tier), "rarity": str(setting("rarity")), "unique": true, "relic": true, "weapon_kind": str(form.get("weapon_kind", "")), "tags": [str(p["form"])]}
	return _built[id]


## The form's own bonuses at `main` of the budget, the trait's at the rest, no stat past its `most`.
static func _effects(form: Dictionary, tr: Dictionary, slot: String, tier: int) -> Array:
	var budget := float(setting("budget")[slot][tier - 1])
	var stats := {}
	var sum := 0.0
	for e in form["effects"]:
		sum += maxf(0.0, float(e["value"]))
	for e in form["effects"]:
		if float(e["value"]) > 0.0:
			stats[str(e["stat"])] = budget * float(setting("main")) * float(e["value"]) / sum
	for k in tr["effects"]:
		stats[k] = float(stats.get(k, 0.0)) + budget * (1.0 - float(setting("main"))) * float(tr["effects"][k])
	var out: Array = []
	var keys: Array = stats.keys()
	keys.sort()
	for k in keys:
		var v := maxf(0.01, snappedf(minf(float(stats[k]), float(setting("most")[k][tier - 1])), 0.01))
		out.append({"stat": k, "value": v})
	return out


static func weapon_kind(id: String) -> String:
	return str(build(id).get("weapon_kind", ""))


## How a treasure shows on a figure, as an entry of gear.json's `items`: its material's finish, and its trait's glow (a weapon) or cape (armour).
static func look(id: String) -> Dictionary:
	var p := parse(id)
	if p.is_empty() or str(p["slot"]) == "trinket":
		return {}
	var tr := _trait_def(p["trait"])
	var out := {}
	for k in data()["finish"]:
		if data()["finish"][k].has(p["material"]):
			out[k] = str(data()["finish"][k][p["material"]])
	if str(p["slot"]) == "weapon":
		out["glow"] = str(tr["glow"])
	else:
		out["cape"] = str(tr["cape"])
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	return problems(data())


static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	var w := "relics.json: "
	for k in ["settings", "forms", "first", "last", "finish", "traits", "text"]:
		if not dat.has(k):
			bad.append(w + k + " is missing")
	if not bad.is_empty():
		return bad
	GameData.load_all()
	var s: Dictionary = dat["settings"]
	for k in ["main", "price", "rarity", "never_of", "budget", "most"]:
		if not s.has(k):
			bad.append(w + "settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	var tiers := GameLoot.top_tier()
	var labels := GameItems._effect_labels()
	if not GameDungeonFloors._num(s["main"], 0.3, 0.95):
		bad.append(w + "settings.main must be from 0.3 to 0.95")
	if not GameLoot.data()["_rarity"].has(str(s["rarity"])) or str(s["rarity"]) in GameGems.setting("bonus_rarities"):
		bad.append(w + "settings.rarity must be a rarity of loot.json that adds no room for a gem")
	var rows := {"price": s["price"]}
	for slot in GameItems.SLOTS:
		rows["budget." + slot] = s["budget"].get(slot)
	for stat in s["most"]:
		rows["most." + str(stat)] = s["most"][stat]
		if not labels.has(str(stat)):
			bad.append(w + "most names the unknown stat '%s'" % stat)
	for k in rows:
		var a: Variant = rows[k]
		if typeof(a) != TYPE_ARRAY or (a as Array).size() != tiers or (a as Array).any(func(v): return not GameDungeonFloors._num(v, 0.0001, 1e6)) or range(1, tiers).any(func(i): return float(a[i]) < float(a[i - 1])):
			bad.append(w + "settings.%s needs a number above 0 for each tier, never falling" % k)
	if not bad.is_empty():
		return bad
	# never better than the named unique things that are found: in all, and in any one stat
	var best := {}
	var most := {}
	for id in GameData.items:
		var it: Dictionary = GameData.items[id]
		if not bool(it.get("unique", false)) or str(it.get("slot", "")) == "" or it.has("subclass"):
			continue
		var sum := 0.0
		for e in it["effects"]:
			sum += float(e["value"])
			for t in range(int(it["tier"]), tiers + 1):
				var mk := "%s|%d" % [e["stat"], t]
				most[mk] = maxf(float(most.get(mk, 0.0)), float(e["value"]))
		var bk := "%s|%d" % [it["slot"], int(it["tier"])]
		best[bk] = maxf(float(best.get(bk, 0.0)), sum)
	for t in range(1, tiers + 1):
		for slot in GameItems.SLOTS:
			if float(s["budget"][slot][t - 1]) > float(best.get("%s|%d" % [slot, t], INF)):
				bad.append(w + "a %s of tier %d would be better than the best unique one" % [slot, t])
		for stat in s["most"]:
			if float(s["most"][stat][t - 1]) > float(most.get("%s|%d" % [stat, t], INF)):
				bad.append(w + "%s at tier %d is more than any unique thing gives" % [stat, t])
	var forms: Dictionary = GameLoot.data()["_form"]
	var slots := {}
	for f in dat["forms"]:
		if not forms.has(str(f)):
			bad.append(w + "forms names '%s', which loot.json does not have" % f)
			continue
		slots[str(forms[f]["slot"])] = true
		for e in forms[f]["effects"]:
			if float(e["value"]) > 0.0 and not s["most"].has(str(e["stat"])):
				bad.append(w + "most has no bound for %s, which a %s gives" % [e["stat"], f])
	for slot in GameItems.SLOTS:
		if not slots.has(slot):
			bad.append(w + "no form for the slot '%s'" % slot)
	for list in [dat["first"]] + GameItems.SLOTS.map(func(x): return dat["last"].get(x, [])):
		if typeof(list) != TYPE_ARRAY or (list as Array).size() < 8 or (list as Array).any(func(x): return str(x) == "" or str(x).contains(":") or str(x).contains("+")):
			bad.append(w + "first and each slot's last need eight or more words with no ':' or '+'")
	for pair in [["metal", "metals"], ["wood", "woods"], ["leather", "leathers"]]:
		for m in dat["finish"].get(pair[0], {}):
			if not GameMaterials.has(str(m)):
				bad.append(w + "finish.%s names '%s', which is no material" % [pair[0], m])
	var likes := {}
	var seen := {}
	for t in dat["traits"]:
		var id := str(t.get("id", ""))
		if id == "" or id.contains(":") or seen.has(id) or str(t.get("name", "")) == "" or str(t.get("story", "")) == "" or not Color.html_is_valid(str(t.get("glow", ""))) or not Color.html_is_valid(str(t.get("cape", ""))):
			bad.append(w + "the trait '%s' needs an id of its own, a name, a story, a glow and a cape" % id)
		seen[id] = true
		var sum := 0.0
		for k in t.get("effects", {}):
			sum += float(t["effects"][k])
			if not s["most"].has(k):
				bad.append(w + "the trait '%s' gives %s, which has no bound" % [id, k])
		if absf(sum - 1.0) > 0.001:
			bad.append(w + "the shares of the trait '%s' must add up to 1" % id)
		for l in t.get("like", []):
			likes[str(l)] = true
			if str(l) not in GameDungeons.dungeon_ids():
				bad.append(w + "the trait '%s' is like '%s', which is no dungeon" % [id, l])
	for id in GameDungeons.dungeon_ids():
		if not likes.has(id):
			bad.append(w + "no trait for the kin of %s" % id)
	for k in ["name", "description"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append(w + "the text '%s' is missing" % k)
	return bad
