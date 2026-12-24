## The family hall (roadmap items 25-27): the data and text of data/game/family_hall.json, the hall's own view of the
## dynasty (portraits, the heirlooms on the wall, a timeline) and the side-by-side comparison of the heirs a death leaves.
## Everything here reads the dynasty and changes nothing: no dice, no saved state, so a hall that is never opened (and
## the autopilot, which never opens it) plays exactly as before. Logic only; ui/play/hall_panel.gd draws it.
class_name GameHall
extends RefCounted

const STATS := ["str", "mag", "agi", "vit"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var v: Variant = GameData.load_json("res://data/game/family_hall.json")
		_cache = v if typeof(v) == TYPE_DICTIONARY else {}
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"].get(key, "[%s]" % key)), vals)


## --------------------------------------------------------------- the hall

## One entry per heir the dynasty keeps, oldest first: {gen, name, race_id, class_id, level, living, cause, color}.
## Heirs folded into the Ages are only counted (`folded`).
static func portraits(d: GameDynasty) -> Dictionary:
	var tree := GameFamilyTree.tree(d)
	var out: Array = []
	for g in tree["generations"]:
		for n in g["heirs"]:
			var cls: Dictionary = GameData.classes.get(str(n["class_id"]), {})
			var p := {"gen": int(g["gen"]), "name": str(n["name"]), "race_id": str(n["race_id"]), "class_id": str(n["class_id"]),
				"level": int(n["level"]), "living": bool(n["living"]), "cause": str(n["cause"]), "color": str(cls.get("color", "#cccccc"))}
			p.merge(GameBloodline.portrait_extras(d, {"gen": p["gen"], "living": p["living"], "cause": p["cause"], "kills": _kills_of(d, p["gen"], p["living"])}))
			p["carried"] = [] if p["living"] else carried_lines(_gear_of(d, p["gen"]))
			out.append(p)
	return {"folded": int(tree["folded"]), "heirs": out}


## What the heir of generation `gen` slew, from the living heir or the record history keeps ({} when it is not kept).
static func _kills_of(d: GameDynasty, gen: int, living: bool) -> Dictionary:
	if living and d.heir != null:
		return d.heir.kills
	for r in d.history:
		if int(r.get("gen", -1)) == gen and typeof(r.get("kills")) == TYPE_DICTIONARY:
			return r["kills"]
	return {}


static func _gear_of(d: GameDynasty, gen: int) -> Dictionary:
	for r in d.history:
		if int(r.get("gen", -1)) == gen and typeof(r.get("gear")) == TYPE_DICTIONARY:
			return r["gear"]
	return {}


## What an heir has on them, for their record: {worn: [ids], pack: {id: how many}, potions: n}, empty parts left out. Bags
## are counted with what is in them.
static func carried(h: GameHeir) -> Dictionary:
	var worn: Array = []
	# in a fixed order, never the dictionary's: a loaded save has its keys sorted, and the record must be the same
	var slots := h.equipment.keys()
	slots.sort()
	var main: Array = ["weapon", "armor", "trinket"]
	for slot in main + slots.filter(func(s): return s not in main):
		if str(h.equipment.get(slot, "")) != "":
			worn.append(str(h.equipment[slot]))
	var pack := {}
	var held: Array = h.inventory.duplicate()
	var bags := h.bags.keys()
	bags.sort()
	for bag in bags:
		if GameBags.reachable(h, str(bag)):
			held.append_array(h.bags[bag])
	for id in held:
		var base := GameBags.base_id(str(id))
		pack[base] = int(pack.get(base, 0)) + 1
	var out := {}
	if not worn.is_empty():
		out["worn"] = worn
	if not pack.is_empty():
		out["pack"] = pack
	if h.potions > 0:
		out["potions"] = h.potions
	return out


## A saved record of gear made safe.
static func clean_carried(v: Variant) -> Dictionary:
	var raw := GameLoad.dict(v)
	var out := {}
	var worn := GameLoad.strs(raw.get("worn", []))
	if not worn.is_empty():
		out["worn"] = worn
	var pack := {}
	var held := GameLoad.dict(raw.get("pack"))
	for id in held:
		if GameLoad.is_num(held[id]) and int(held[id]) > 0:
			pack[id] = GameLoad.whole(held[id], 1, 1)
	if not pack.is_empty():
		out["pack"] = pack
	if GameLoad.is_num(raw.get("potions")) and int(raw["potions"]) > 0:
		out["potions"] = GameLoad.whole(raw["potions"], 1, 1)
	return out


## The lines a portrait shows for a record of gear: what was worn, then the pack (its first few kinds, then a count of the rest).
static func carried_lines(gear: Dictionary) -> Array:
	var out: Array = []
	var worn: Array = gear.get("worn", []).map(func(id): return GameItems.item_name(str(id)))
	if not worn.is_empty():
		out.append(text("carried_worn", {"items": ", ".join(worn)}))
	var bits: Array = []
	var pack: Dictionary = gear.get("pack", {})
	var ids := pack.keys()
	ids.sort()
	var shown := int(setting("carried_pack_shown"))
	for id in ids.slice(0, shown):
		var n := int(pack[id])
		bits.append(GameItems.item_name(str(id)) if n == 1 else text("carried_many", {"n": GameText.num(n), "item": GameItems.item_name(str(id))}))
	if ids.size() > shown:
		bits.append(text("carried_more", {"n": GameText.num(ids.size() - shown)}))
	if int(gear.get("potions", 0)) > 0:
		bits.append(text("carried_potions", {"n": GameText.num(int(gear["potions"]))}))
	if not bits.is_empty():
		out.append(text("carried_pack", {"items": ", ".join(bits)}))
	return out


## The heirlooms on the wall, in the order the house took them: GameHeirlooms.describe for each, without its upgrade price.
static func wall(d: GameDynasty) -> Array:
	var out: Array = []
	for i in d.heirlooms.size():
		var h := GameHeirlooms.describe(d, i)
		if h.is_empty():
			continue
		out.append({"name": str(h["name"]), "level": int(h["level"]), "level_name": str(h["level_name"]), "line": str(h["line"]),
			"effect": str(h["effect"]), "worked": str(h["worked"])})
	return out


## The timeline, oldest first, one line for each thing the dynasty's own records say: {gen, kind, text}. Each kept heir is told
## in turn (takes up the house, marries, has children, dies or lives on), with the milestones and the grudges of their
## generation after. It is capped at `timeline_max` lines (the newest are kept).
static func timeline(d: GameDynasty) -> Array:
	var tree := GameFamilyTree.tree(d)
	var ages := {}
	for rec in d.history:
		ages["%d|%s" % [int(rec.get("gen", 1)), str(rec.get("name", ""))]] = int(rec.get("age", 0))
	var by_gen := {}
	for g in tree["generations"]:
		by_gen[int(g["gen"])] = []
	for g in tree["generations"]:
		var gen := int(g["gen"])
		for n in g["heirs"]:
			var lines: Array = by_gen[gen]
			var race: String = str(GameData.races.get(str(n["race_id"]), {}).get("name", n["race_id"]))
			var cls: String = str(GameData.classes.get(str(n["class_id"]), {}).get("name", n["class_id"]))
			lines.append({"gen": gen, "kind": "heir", "text": text("tl_heir", {"name": n["name"], "a_race": GameText.a_an(race), "cls": cls})})
			if str(n["spouse"]) != "":
				lines.append({"gen": gen, "kind": "married", "text": text("tl_married", {"name": str(n["name"]).split(" ")[0], "spouse": n["spouse"]})})
			if not (n["children"] as Array).is_empty():
				lines.append({"gen": gen, "kind": "children", "text": text("tl_children", {"names": ", ".join(n["children"])})})
			if bool(n["living"]):
				lines.append({"gen": gen, "kind": "living", "text": text("tl_living", {"name": n["name"], "level": n["level"]})})
			else:
				var age: int = int(ages.get("%d|%s" % [gen, n["name"]], 0))
				var ended := text("tl_stepped_down", {"name": n["name"], "age": age}) if str(n["cause"]) == "stepped down" else text("tl_died", {"name": n["name"], "age": age, "cause": n["cause"]})
				lines.append({"gen": gen, "kind": "died", "text": ended})
	var ids := d.achievements.keys()
	ids.sort()
	for id in ids:
		var a: Variant = d.achievements[id]
		if typeof(a) != TYPE_DICTIONARY or not GameAchievements.known(id):
			continue
		var gen := int(a.get("gen", 1))
		if not by_gen.has(gen):
			by_gen[gen] = []
		by_gen[gen].append({"gen": gen, "kind": "milestone", "text": text("tl_milestone", {"name": str(GameAchievements.def(str(id)).get("name", id))})})
	for r in d.rivals:
		var gen := int(r.get("gen", 1))
		if not by_gen.has(gen):
			by_gen[gen] = []
		by_gen[gen].append({"gen": gen, "kind": "passed", "text": text("tl_passed", {"name": r.get("name", "")})})
	var crowned := GameCrown.first_raised(d)   # the year the house became more than a house (GameCrown)
	if crowned > 0:
		if not by_gen.has(crowned):
			by_gen[crowned] = []
		by_gen[crowned].append({"gen": crowned, "kind": "crown", "text": GameCrown.text("timeline")})
	var gens := by_gen.keys()
	gens.sort()
	var out: Array = []
	for g in gens:
		out.append_array(by_gen[g])
	var cap := int(setting("timeline_max"))
	return out.slice(out.size() - cap) if out.size() > cap else out


## --------------------------------------------------------------- comparing heirs

## How strong an heir looks on paper: the four base stats, a little for each good trait, a little less for each curse.
static func score(c: GameHeir) -> float:
	var s := 0.0
	for k in STATS:
		s += c.base_of(k)
	for id in c.traits:
		s += -3.0 if str(GameData.trait_def(id).get("category", "")) == "curse" else 3.0
	return s


## The heirs side by side: {rows: [{key, label, values: [str], best: [bool]}], risk: [str], names: [str]}. A row's `best` marks the
## candidate that leads it (more is better, except the fate value, where less is). Candidates stay in the order of `cands`.
static func compare(cands: Array) -> Dictionary:
	var names: Array = []
	for c in cands:
		names.append(c.name)
	var rows: Array = []
	rows.append(_row("kind", "Race and class", cands, func(c): return "%s %s" % [c.race()["name"], c.cls()["name"]], Callable()))
	for k in STATS:
		var stat: String = k
		rows.append(_row(stat, stat.to_upper(), cands, func(c): return GameText.num(int(round(c.base_of(stat)))), func(c): return c.base_of(stat)))
	rows.append(_row("life", "Expected lifespan", cands, func(c): return "~%d years" % int(c.lifespan), func(c): return c.lifespan))
	rows.append(_row("fate", "Fate value", cands, func(c): return "%d%%" % int(round(c.fate_value * 100.0)), func(c): return -c.fate_value))
	rows.append(_row("traits", "Traits", cands, func(c): return ", ".join(c.traits.map(func(t): return GameData.trait_name(t))) if not c.traits.is_empty() else "none", func(c): return score(c)))
	rows.append(_row("hidden", "Carried hidden", cands, func(c): return ", ".join(c.dormant.map(func(t): return GameData.trait_name(t))) if not c.dormant.is_empty() else "none", Callable()))
	var risk: Array = []
	for i in cands.size():
		var best_other := -1.0e9
		for j in cands.size():
			if j != i and GameGrudges.is_child(cands[j]):
				best_other = maxf(best_other, score(cands[j]))
		risk.append(GameGrudges.risk_text(cands[i], best_other) if GameGrudges.is_child(cands[i]) and best_other > -1.0e8 else "")
	return {"names": names, "rows": rows, "risk": risk}


static func _row(key: String, label: String, cands: Array, show: Callable, rank: Callable) -> Dictionary:
	var vals: Array = []
	var best: Array = []
	var top := -1.0e18
	var ranks: Array = []
	for c in cands:
		vals.append(str(show.call(c)))
		var r := float(rank.call(c)) if rank.is_valid() else 0.0
		ranks.append(r)
		top = maxf(top, r)
	var distinct := false
	for r in ranks:
		if not is_equal_approx(r, top):
			distinct = true
	for r in ranks:
		best.append(rank.is_valid() and distinct and is_equal_approx(r, top))
	return {"key": key, "label": label, "values": vals, "best": best}


## Problems with the data, one readable line each; [] when it is sound.
static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("family_hall.json has no '%s'" % k)
	for k in ["wedding", "child", "trouble"]:
		if typeof(dat.get(k)) != TYPE_ARRAY or (dat[k] as Array).is_empty():
			bad.append("family_hall.json has no '%s' list" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["feast_cost_share", "feast_cost_min", "shrine_cost_share", "shrine_cost_min", "rival_max", "rival_gens", "grudge_base", "grudge_gap_scale",
			"grudge_max", "trouble_cap_per_call", "peace_cost_share", "peace_cost_min", "timeline_max", "carried_pack_shown"]:
		if not s.has(k) or typeof(s[k]) not in [TYPE_INT, TYPE_FLOAT] or float(s[k]) < 0.0:
			bad.append("family_hall: setting '%s' must be a number, 0 or more" % k)
	if not bad.is_empty():
		return bad
	if float(s["grudge_max"]) > 1.0 or float(s["grudge_base"]) > float(s["grudge_max"]):
		bad.append("family_hall: grudge_base must not pass grudge_max, and grudge_max is at most 1")
	if int(s["rival_max"]) < 1 or int(s["rival_gens"]) < 1:
		bad.append("family_hall: rival_max and rival_gens must be at least 1")
	var ids := {}
	for key in ["wedding", "child"]:
		for o in dat[key]:
			var id := str(o.get("id", ""))
			if id == "" or str(o.get("label", "")).strip_edges() == "" or str(o.get("blurb", "")).strip_edges() == "":
				bad.append("family_hall: a %s choice needs an id, a label and a blurb" % key)
			if ids.has(key + id):
				bad.append("family_hall: two %s choices are called '%s'" % [key, id])
			ids[key + id] = true
			if str(o.get("effect", "")) not in ["awaken", "calm", "none"]:
				bad.append("family_hall: %s choice %s has no known effect" % [key, id])
			if str(o.get("effect", "")) != "none" and not s.has(str(o.get("chance", ""))):
				bad.append("family_hall: %s choice %s names a chance setting that does not exist" % [key, id])
			var cost := str(o.get("cost", ""))
			if cost != "" and (not s.has(cost + "_cost_share") or not s.has(cost + "_cost_min")):
				bad.append("family_hall: %s choice %s names a cost that has no settings" % [key, id])
			if str(o.get("needs", "")) not in ["", "dormant", "curse"]:
				bad.append("family_hall: child choice %s needs something unknown" % id)
	if not (dat["child"] as Array).any(func(o): return str(o.get("needs", "")) == "" and str(o.get("effect", "")) == "none"):
		bad.append("family_hall: a child must always have a choice that needs nothing and changes nothing")
	if not (dat["wedding"] as Array).any(func(o): return str(o.get("cost", "")) == "" and str(o.get("effect", "")) == "none"):
		bad.append("family_hall: a wedding must always have a free choice that changes nothing")
	for o in dat["trouble"]:
		if str(o.get("takes", "")) not in ["gold", "potion", "hp"] or float(o.get("weight", 0)) <= 0.0:
			bad.append("family_hall: trouble %s must take gold, potion or hp and have a weight" % o.get("id", "?"))
		if not dat["text"].has("trouble_" + str(o.get("id", ""))):
			bad.append("family_hall: trouble %s has no text" % o.get("id", "?"))
	for o in dat["wedding"]:
		if not dat["text"].has("result_" + str(o.get("id", ""))):
			bad.append("family_hall: wedding %s has no result text" % o.get("id", "?"))
	return bad
