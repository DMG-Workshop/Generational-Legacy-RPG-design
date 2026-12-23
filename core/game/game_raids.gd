## Raids and theft on the house (roadmap item 61). A house with something worth taking can be raided as the years
## pass: GameDynasty._pass_years asks here, and for each whole year the world clock crosses a raid may come, rolled on
## dice keyed on the dynasty seed and the year, never the dynasty's. What is worth taking is animals in the pens and a
## house that has been built (the Hall, the Yard, the Ranch). It arrives as an event (the ones marked `raid` in
## events.json), so the heir settles it on the event screen: trust the guards, ride out and fight, pay, or try a
## trick. Guards deter a raid and help beat it off (GameRanch.guard_cut). A house that keeps nothing and has built
## nothing is never raided, so the autopilot, which does neither, is untouched. Data: data/creatures/raids.json.
## **The whole house defends (houses founded since `RULES_GEN`):** besides the guards, the companions, the walls and gates the family
## built and the estate's guard captain stand in the way (`defence_of`, summed by GameDefence.strength). They put raids off, beat them
## off, cut what is taken, and the companions who stood can be hurt (never killed). A **rival house** (GameRivals) whose feeling for the
## family is bad enough may raid too: it is told a year ahead (`rival_log.threat`), and calls it off if the quarrel is mended.
class_name GameRaids
extends RefCounted

const RULES_GEN := 2        # the family_gen (GameKin.FAMILY_GEN) from which the whole house defends and rivals may raid
const WALL_PIECES := ["wall", "door"]   # what keeps raiders out: not worth stealing, so it draws none
const WORDS := ["none", "weak", "fair", "strong", "great"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json("res://data/creatures/raids.json")
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func kinds() -> Array:
	var ids: Array = data()["kinds"].keys()
	ids.sort()
	return ids


static func new_rules(d: GameDynasty) -> bool:
	return d.family_gen >= RULES_GEN


## What the animals the house keeps would fetch alive: the stock a raider sees.
static func stock_value(d: GameDynasty) -> int:
	var total := 0
	for e in d.roster:
		total += GameRanch.sell_price(e, d)
	return total


## What the house itself is worth to a raider: part of what was paid to build it (each track's levels at the
## house's own prices), by `house_value_share`.
static func house_value(d: GameDynasty) -> int:
	var base := float(GameData.bal("house_base_cost"))
	var growth := float(GameData.bal("house_cost_growth"))
	var spent := 0.0
	for track in GameHouse.TRACKS:
		for i in GameHouse.level(d, track):
			spent += base * pow(growth, i)
	var built := float(_lure(d)) * float(GameBuild.data()["repair"]["built_piece_value"])   # and the pieces built in the open world
	return int(round((spent + built) * float(setting("house_value_share"))))


## How many built pieces a raider would come for: every one, but for the walls and doors since `RULES_GEN` (what keeps raiders out
## must not draw them).
static func _lure(d: GameDynasty) -> int:
	if not new_rules(d) or d.built.is_empty():
		return d.built.size()
	var n := 0
	for k in d.built:
		if not WALL_PIECES.has(str(d.built[k])):
			n += 1
	return n


## Whether the heir holds a purse worth a raid, from `plain_min_gold` up: a plain house with a full purse is a target
## too, but only a small one (see `chance`).
static func has_purse(d: GameDynasty) -> bool:
	return d.heir != null and d.heir.gold >= int(setting("plain_min_gold"))


## Whether there is anything to raid: animals in the pens, a house that has been built, or a purse worth taking.
static func has_target(d: GameDynasty) -> bool:
	return not d.roster.is_empty() or house_value(d) > 0 or has_purse(d)


## What a raider sees to take: the stock and the house.
static func valuables(d: GameDynasty) -> int:
	return stock_value(d) + house_value(d)


# ---------------------------------------------------------------- the defence

## How full the guard creatures' watch is, 0 to 1.
static func guard_share(d: GameDynasty) -> float:
	return GameRanch.guard_cut(d) / float(GameRanch.data()["work"]["guard_cut_max"])


## The companions who would stand with the house: [{id, name, power}]. All in the family's service are at home or with the heir. Power is
## 1 for a plain able fighter: their class's guard share (GameCompanions.class_mult), their own gifts, their health, less what old age
## has taken, times what their order makes of them (`order_mult`). One too hurt to guard (`guard_min_hp_frac`) stays out of it.
static func defenders(d: GameDynasty) -> Array:
	var out: Array = []
	if not new_rules(d):
		return out
	var orders: Dictionary = data()["defence"]["order_mult"]
	for m in d.party.members:
		var id := str(m["id"])
		var health := clampf(float(m["hp"]) / float(maxi(1, d.party._body(d, m).max_hp())), 0.0, 1.0)
		if health < float(GameCompanions.setting("guard_min_hp_frac")):
			continue
		var gifts := 1.0 + float((GameParty.def(id).get("bonus", {}) as Dictionary).get("all_stats", 0.0))
		out.append({"id": id, "name": str(m["name"]), "power": GameCompanions.class_mult(id, "guard") * gifts * health
			* (1.0 - d.party.decline(d, id)) * float(orders.get(GameCompanions.order_of(d, id), 1.0))})
	return out


## The walls and gates standing on the ground, whole ones counting 1 (a sturdier wood more), damaged ones `damaged_share` of it.
static func walls_of(d: GameDynasty) -> Dictionary:
	var rules: Dictionary = data()["defence"]
	var out := {"walls": 0.0, "gates": 0.0}
	for k in d.built:
		var kind := str(d.built[k])
		if not WALL_PIECES.has(kind) or not str(k).contains(",%d," % GameBuild.SURFACE):
			continue
		var worth := 1.0 + float(rules["sturdy_bonus"]) * float(GameWoods.sturdy(GameWoods.timber_of(d, str(k))))
		if d.damage.has(k):
			worth *= float(rules["damaged_share"])
		out["walls" if kind == "wall" else "gates"] += worth
	return out


## The home's defence: GameDefence.strength of all that stands in a raider's way, {share, lines}. A house from before `RULES_GEN` has its
## guard creatures alone.
static func defence_of(d: GameDynasty) -> Dictionary:
	var parts := {"guards": guard_share(d)}
	if new_rules(d):
		parts["defenders"] = defenders(d).map(func(c): return c["power"])
		parts.merge(walls_of(d))
		if not GameEstate.servant(d, "guard_captain").is_empty():
			parts["captain"] = GameEstate.staff_effect(d, "guard_captain")
	return GameDefence.strength(parts, data()["defence"])


## The share of the whole defence the house has, 0 to 1.
static func strength(d: GameDynasty) -> float:
	return float(defence_of(d)["share"]) if new_rules(d) else guard_share(d)


## What a defence leaves of a loss when raiders do get in: 1 with none (and before `RULES_GEN`, when GameRanch.guarded_loss alone cuts it).
static func spared(d: GameDynasty) -> float:
	return 1.0 - float(GameRanch.data()["work"]["guard_cut_max"]) * strength(d) if new_rules(d) else 1.0


## Who and what stands: "the guards, Bren Cask and the walls", or "" with nothing.
static func who_stands(d: GameDynasty) -> String:
	var lines: Dictionary = defence_of(d)["lines"]
	var names: Array = []
	if float(lines["guards"]) > 0.0:
		names.append(text("line_guards"))
	for c in defenders(d):
		names.append(c["name"])
	if float(lines["captain"]) > 0.0:
		names.append(text("line_captain"))
	if float(lines["walls"]) > 0.0:
		names.append(text("line_walls_gates" if float(lines["gates"]) > 0.0 else "line_walls"))
	return GameParty.names_text(names)


## The home's defence in a line for the House panel ("" for a house from before `RULES_GEN`).
static func defence_line(d: GameDynasty) -> String:
	if not new_rules(d) or d.heir == null:
		return ""
	var share := strength(d)
	if share <= 0.0:
		return text("defence_none")
	return text("defence_line", {"word": _word(share), "pct": str(int(round(share * 100.0))), "who": who_stands(d)})


## The same for the raid now waiting, with the odds of leaving it to them ("" when no raid waits).
static func raid_line(d: GameDynasty) -> String:
	if not new_rules(d) or d.heir == null:
		return ""
	var kind := waiting(d)
	if kind == "":
		return ""
	var share := strength(d)
	if share <= 0.0:
		return text("raid_none")
	return text("raid_line", {"word": _word(share), "who": who_stands(d), "pct": str(int(round(beat_off_chance(d, kind) * 100.0)))})


## The kind of the raid that is the waiting event, or "".
static func waiting(d: GameDynasty) -> String:
	if d.pending_event.is_empty():
		return ""
	var id := str(d.pending_event.get("id", ""))
	for kind in data()["kinds"]:
		if str(data()["kinds"][kind]["event"]) == id:
			return str(kind)
	return ""


static func _word(share: float) -> String:
	return text("word_" + str(WORDS[0 if share <= 0.0 else clampi(1 + int(floor(share * 4.0)), 1, WORDS.size() - 1)]))


## How far the defence puts raiders off, 0 to deter_share: none with no defence, the most with the most.
static func deterrence(d: GameDynasty) -> float:
	return strength(d) * float(setting("deter_share"))


## The chance that a raid comes in a year: 0 with nothing kept, built or held. A house with only a purse (no animals,
## nothing built) is raided at the flat `plain_chance`, whatever the purse (it grows without bound, so counting it
## would make a rich house a raid a year). Otherwise more with more to take, less with guards.
static func chance(d: GameDynasty) -> float:
	if not has_target(d):
		return 0.0
	if d.roster.is_empty() and house_value(d) <= 0:
		return float(setting("plain_chance")) * (1.0 - deterrence(d)) * GameFactions.raid_mult(d) * (1.0 - GameHeirlooms.effect(d, "raid_cut")) * GameSubclass.perk(d.heir, "raid_mult")
	var c := float(setting("base_chance")) + float(setting("per_stock_gold")) * float(valuables(d))
	return clampf(c, 0.0, float(setting("max_chance"))) * (1.0 - deterrence(d)) * GameFactions.raid_mult(d) * (1.0 - GameHeirlooms.effect(d, "raid_cut")) * GameSubclass.perk(d.heir, "raid_mult")


## The chance the defence beats a raid off outright when the heir trusts to it: 0 with none, less against a stronger kind (its `force`).
static func beat_off_chance(d: GameDynasty, kind: String = "") -> float:
	var force := float(data()["kinds"].get(kind, {}).get("force", 1.0))
	return GameDefence.against(strength(d), force) * float(setting("beat_off_max"))


## Whether this kind of raid has anything to take now.
static func applicable(d: GameDynasty, kind: String) -> bool:
	var takes := str(data()["kinds"][kind]["takes"])
	if takes == "gold":
		return d.heir != null and d.heir.gold > 0
	if takes == "item":
		return d.heir != null and not d.heir.inventory.is_empty()
	if takes == "pieces":
		return not d.built.is_empty()
	return not d.roster.is_empty()


## Time passes: for each whole year the world clock crossed, a raid may come. At most one is started, and none while
## an event is waiting. `year_end` is the world's year now (a parameter so a test can set it).
static func on_years(d: GameDynasty, years: float, msgs: Array, year_end: float = -1.0) -> void:
	var threat := GameRivals.threat(d)
	if (not has_target(d) and threat.is_empty()) or years <= 0.0 or d.state != "life" or GameCreative.safe(d):   # a creative safe house is never raided
		return
	var end := d.world.year if year_end < 0.0 else year_end
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		if d.has_pending_event():
			return
		if new_rules(d) and _rival_year(d, y, msgs):
			return
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "raid", y])
		if r.randf() >= chance(d):
			continue
		var kind := _pick(d, r)
		if kind == "":
			continue
		var ev_id := str(data()["kinds"][kind]["event"])
		if not GameEvents.begin(d, ev_id, "raid"):
			continue
		_arrives(d, "comes", msgs)
		return


## A raid has begun as the waiting event: it is counted and told.
static func _arrives(d: GameDynasty, key: String, msgs: Array) -> void:
	d.flags[str(setting("counter_flag"))] = int(d.flags.get(str(setting("counter_flag")), 0)) + 1
	_tell(d, text(key, {"title": GameEvents.event_title(d)}), msgs)


static func _tell(d: GameDynasty, line: String, msgs: Array) -> void:
	d._say(line)
	msgs.append(line)


# ---------------------------------------------------------------- a rival house's raid

## The chance in a year that rival house `id` sets out against the family: 0 unless its feeling is at `raid_below` or worse, more the
## worse it is (to half as much again), less with a good defence. A house bound by marriage never does.
static func rival_chance(d: GameDynasty, id: String) -> float:
	var below := float(GameRivals.setting("raid_below"))
	var feel := float(GameRivals.relation(d, id))
	if feel > below or GameMatches.is_kin_house(d, id):
		return 0.0
	return float(GameRivals.setting("raid_yearly")) * clampf(feel / below, 1.0, 1.5) * (1.0 - deterrence(d))


## Year `y` of the quarrel with the rival houses, on dice of its own. A house that set out last year rides in (or, the quarrel mended,
## goes home); else, `raid_rest_years` after the last such raid, one may set out, and says so a whole year ahead. True when something
## happened that ends the year's rolls.
static func _rival_year(d: GameDynasty, y: int, msgs: Array) -> bool:
	var t := GameRivals.threat(d)
	if not t.is_empty():
		var id := str(t["rival"])
		var house := GameRivals.house_name(d, id)
		if float(GameRivals.relation(d, id)) > float(GameRivals.setting("raid_below")) or GameMatches.is_kin_house(d, id):
			d.rival_log.erase("threat")
			_tell(d, text("rival_stands_down", {"house": house}), msgs)
			return false
		if y == int(t["year"]):
			return true   # (told this very year)
		if not GameEvents.begin(d, str(data()["kinds"]["rivals"]["event"]), "raid"):
			return false
		d.pending_event["rival"] = id
		d.pending_event["rival_house"] = house
		d.pending_event["reason"] = GameRivals.reason(d, id)
		d.rival_log.erase("threat")
		d.rival_log["raided"] = y
		_arrives(d, "rival_comes", msgs)
		return true
	if int(d.rival_log.get("raided", y)) > y:   # a damaged save cannot put it off for ever
		d.rival_log.erase("raided")
	if d.rival_log.has("raided") and y - int(d.rival_log["raided"]) < int(GameRivals.setting("raid_rest_years")):
		return false
	for id in GameRivals.ids():
		var c := rival_chance(d, id)
		if c <= 0.0:
			continue
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "rival_raid", id, y])
		if r.randf() < c:
			d.rival_log["threat"] = {"rival": id, "year": y}
			_tell(d, text("rival_threat", {"house": GameRivals.house_name(d, id), "reason": GameRivals.reason(d, id)}), msgs)
			return true
	return false


## Which kind of raid comes: by weight, among those that have something to take.
static func _pick(d: GameDynasty, r: RandomNumberGenerator) -> String:
	var ids: Array = kinds().filter(func(k): return not data()["kinds"][k].get("rival", false) and applicable(d, str(k)))   # a rival's raid comes of its quarrel (_rival_year)
	var total := 0.0
	for k in ids:
		total += float(data()["kinds"][k]["weight"])
	if total <= 0.0:
		return ""
	var roll := r.randf() * total
	for k in ids:
		roll -= float(data()["kinds"][k]["weight"])
		if roll < 0.0:
			return str(k)
	return str(ids.back())


## The heir trusts the house's defence (an event outcome's `defend`): it beats the raid off, or the raid takes what it came for. The
## companions who stood may be hurt either way, and a rival house's feeling moves by how it went.
## Keyed on the seed, the generation and how many raids there have been. Returns [{t, k}] for the event screen.
static func defend(d: GameDynasty, kind: String) -> Array:
	if d.state != "life" or not data()["kinds"].has(kind):
		return []
	var k: Dictionary = data()["kinds"][kind]
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "defend", d.gen, int(d.flags.get(str(setting("counter_flag")), 0)), kind])
	var rival := str(d.pending_event.get("rival", "")) if bool(k.get("rival", false)) else ""
	var who := str(k["who"]).format({"house": GameRivals.house_of_raid(d)})
	var stood := who_stands(d) if new_rules(d) else ""
	var held := r.randf() < beat_off_chance(d, kind)
	d.raid_end = {"kind": kind, "held": held}   # what the open world shows (GameHomeGuard)
	var out: Array = []
	if held:
		if stood == "" or stood == text("line_guards"):
			out = _said(text("beaten_off", {"who": who}), "good")
		else:
			out = _said(text("held", {"who": who, "stood": stood}), "good")
	else:
		out = _taken(d, k, r)
	out.append_array(_wounds(d, held))
	if rival != "":
		out.append_array(GameRivals.shift(d, rival, int(GameRivals.setting("raid_held_feel" if held else "raid_taken_feel"))))
		for line in GameFamilyDrama.after_raid(d, rival, held):   # a feud goes on, ends, or may begin
			out.append_array(_said(line, "good" if held else "bad"))
	return out


## The companions who stood when the raid came are hurt by it: a share of their health on dice of their own (never the dynasty's), more
## when the raid got in, less behind walls. They are never killed.
static func _wounds(d: GameDynasty, held: bool) -> Array:
	var out: Array = []
	var rules: Dictionary = data()["defence"]
	var lines: Dictionary = {}
	for c in defenders(d):
		if lines.is_empty():
			lines = defence_of(d)["lines"]
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "raid_wound", d.gen, int(d.flags.get(str(setting("counter_flag")), 0)), c["id"]])
		var span: Array = rules["hurt_held" if held else "hurt_taken"]
		var share := r.randf_range(float(span[0]), float(span[1])) * (1.0 - float(lines["walls"])) * (1.0 - float(lines["gates"]))
		var m := d.party.member(str(c["id"]))
		var lost := mini(int(m["hp"]) - 1, int(round(float(d.party._body(d, m).max_hp()) * share)))
		if lost > 0:
			m["hp"] = int(m["hp"]) - lost
			out.append_array(_said(text("wounded", {"name": c["name"], "hp": GameText.num(lost)}), "bad"))
	return out


## The raid gets in and takes what it came for.
static func _taken(d: GameDynasty, k: Dictionary, r: RandomNumberGenerator) -> Array:
	match str(k["takes"]):
		"gold":
			if d.heir.gold <= 0:
				return _said(text("nothing_to_take"), "info")
			var want := maxi(int(setting("steal_gold_min")), int(round(float(d.heir.gold) * float(setting("steal_gold_share")) * GameSaga.mult(d, "loss_mult"))))
			var kept := int(ceil(float(want) * spared(d) - 0.000001)) if new_rules(d) else GameRanch.guarded_loss(d, want)
			var lost := mini(kept, d.heir.gold)
			d.heir.gold -= lost
			var saved := maxi(0, mini(want, d.heir.gold + lost) - lost)
			var vals := {"gold": GameText.num(lost), "saved": GameText.num(saved), "house": GameRivals.house_of_raid(d)}
			if bool(k.get("rival", false)):
				var told := _said(text("rival_stole_saved" if saved > 0 else "rival_stole", vals), "bad")
				if not d.built.is_empty():   # and they hack at what the family built on the way out
					told.append_array(_said(text("rival_broke", {"what": " ".join(GameRepair.vandalise(d, r, int(k.get("breaks", 1))))}), "bad"))
				return told
			var guards_only := not new_rules(d) or who_stands(d) == text("line_guards")
			return _said(text(("stole_gold_saved" if guards_only else "stole_gold_held") if saved > 0 else "stole_gold", vals), "bad")
		"pieces":
			if d.built.is_empty():
				return _said(text("nothing_built"), "info")
			var hits := GameRepair.vandalise(d, r)
			return _said(GameBuild.text("vandals_hit", {"what": " ".join(hits)}), "bad")
		"item":
			if d.heir.inventory.is_empty():
				return _said(text("nothing_carried"), "info")
			var taken: String = str(d.heir.inventory[r.randi() % d.heir.inventory.size()])
			GameBags.lose(d.heir, taken)   # a stolen bag goes with all that is in it
			return _said(text("stole_item", {"item": GameItems.item_name(taken)}), "bad")
		_:
			if d.roster.is_empty():
				return _said(text("no_stock"), "info")
			var e: Dictionary = d.roster[r.randi() % d.roster.size()]
			var def := GameCombat.creature_def(str(e["species"]))
			var vals := {"name": str(e["name"]), "species": str(def.get("name", e["species"])).to_lower()}
			d.roster.erase(e)
			GameBeasts.forget(d, int(e["id"]))
			return _said(text("stole_animal" if str(k["takes"]) == "animal" else "killed_animal", vals), "bad")


static func _said(line: String, kind: String) -> Array:
	return [{"t": line, "k": kind}]


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "kinds", "text"]:
		if not dat.has(k):
			bad.append("raids.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["base_chance", "per_stock_gold", "max_chance", "deter_share", "beat_off_max", "steal_gold_share", "steal_gold_min", "counter_flag", "house_value_share", "plain_min_gold", "plain_chance"]:
		if not s.has(k):
			bad.append("raids.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["base_chance", "max_chance", "deter_share", "beat_off_max", "steal_gold_share", "house_value_share", "plain_chance"]:
		if float(s[k]) < 0.0 or float(s[k]) > 1.0:
			bad.append("raids.json: %s must be between 0 and 1" % k)
	if float(s["max_chance"]) < float(s["base_chance"]):
		bad.append("raids.json: max_chance must be at least base_chance")
	if float(s["per_stock_gold"]) < 0.0 or float(s["steal_gold_min"]) < 0.0:
		bad.append("raids.json: per_stock_gold and steal_gold_min must be 0 or more")
	if dat["kinds"].is_empty():
		bad.append("raids.json: no kinds of raid")
	bad.append_array(GameHomeGuard.errors(dat))
	bad.append_array(GameDefence.rule_errors(dat.get("defence"), "raids.json: defence"))
	var df: Dictionary = dat["defence"] if typeof(dat.get("defence")) == TYPE_DICTIONARY else {}
	for key in ["sturdy_bonus", "damaged_share"]:
		if not GameLoad.is_num(df.get(key)) or float(df[key]) < 0.0 or float(df[key]) > 1.0:
			bad.append("raids.json: defence.%s must be between 0 and 1" % key)
	for key in ["hurt_held", "hurt_taken"]:
		var span: Variant = df.get(key)
		if typeof(span) != TYPE_ARRAY or (span as Array).size() != 2 or float(span[0]) < 0.0 or float(span[1]) < float(span[0]) or float(span[1]) >= 1.0:
			bad.append("raids.json: defence.%s must be a low and a high share under 1" % key)
	for order in GameCompanions.ORDERS:
		if typeof(df.get("order_mult")) != TYPE_DICTIONARY or not GameLoad.is_num(df["order_mult"].get(order)) or float(df["order_mult"][order]) < 0.0:
			bad.append("raids.json: defence.order_mult has no share for the order '%s'" % order)
	if not (dat["kinds"] as Dictionary).get("rivals", {}).get("rival", false):
		bad.append("raids.json: there must be a kind 'rivals' marked rival (a rival house's raid)")
	for kind in dat["kinds"]:
		var k: Dictionary = dat["kinds"][kind]
		if float(k.get("force", 1.0)) <= 0.0:
			bad.append("raids.json: kind '%s' needs a force above 0" % kind)
		for key in ["event", "weight", "takes", "who"]:
			if not k.has(key):
				bad.append("raids.json: kind '%s' has no %s" % [kind, key])
		if k.has("takes") and str(k["takes"]) not in ["gold", "animal", "kill", "item", "pieces"]:
			bad.append("raids.json: kind '%s' takes '%s', which is not gold, animal, kill, item or pieces" % [kind, k["takes"]])
		if k.has("weight") and float(k["weight"]) <= 0.0:
			bad.append("raids.json: kind '%s' needs a positive weight" % kind)
		if k.has("event"):
			var ev := GameEvents.event_def(str(k["event"]))
			if ev.is_empty():
				bad.append("raids.json: kind '%s' names the event '%s', which does not exist" % [kind, k["event"]])
			elif not ev.get("raid", false):
				bad.append("raids.json: the event '%s' is not marked raid (it would turn up while exploring)" % k["event"])
	for ev in GameData.events:
		if ev.get("raid", false):
			var used := false
			for kind in dat["kinds"]:
				if str(dat["kinds"][kind].get("event", "")) == str(ev["id"]):
					used = true
			if not used:
				bad.append("raids.json: the raid event '%s' is used by no kind" % ev["id"])
	for key in ["comes", "beaten_off", "stole_gold", "stole_gold_saved", "nothing_to_take", "stole_animal", "killed_animal", "no_stock", "stole_item", "nothing_carried", "nothing_built",
			"held", "stole_gold_held", "wounded", "defence_line", "defence_none", "raid_line", "raid_none", "line_guards", "line_captain", "line_walls", "line_walls_gates",
			"word_none", "word_weak", "word_fair", "word_strong", "word_great", "rival_threat", "rival_stands_down", "rival_comes", "rival_stole", "rival_stole_saved", "rival_broke"]:
		if not dat["text"].has(key):
			bad.append("raids.json: text.%s is missing" % key)
	return bad
