## Events with skill checks and degrees of success. Content lives in data/events/events.json,
## tuning in data/game/balance.json (event_* keys). An event waiting for the player is stored in
## GameDynasty.pending_event:
##   {id, heir, place, source, stage: "choose"}                 while a choice is awaited
##   {..., stage: "result", result: {choice_text, roll, ...}}    after the choice, until dismissed
##
## Event: id, title, text, where {types, biomes, places}, requires {min_gen, max_gen (generations
## within the Age), min_level, flags, not_flags, traits (any)}, weight, once (once each Age),
## lasting (with once: once for the house, ever), choices (2-4). Choice: text, requires {traits,
## race, class, item (one or a list), flag (+ reason), min_level, min_gold, any, reason},
## check {attr, dc, bonus_if [{race|class|trait, value}]}, outcomes {crit_success, success,
## failure, crit_failure} or {always}. Outcome: EFFECT_KEYS. Texts may use {heir} {house} {place}
## {founder} {generations} (since the founder) {ancestor}, on a rival house's raid {rival} and {reason}, and on a town's event (`kingdom`, GameWatch, GameLeague) {town}, {foe} and {ask}. validate() lists anything wrong with the data.
class_name GameEvents
extends RefCounted

const DEGREES := ["crit_failure", "failure", "success", "crit_success"]
## The label of a check's degree ("Success"); "always" has none.
static func degree_label(degree: String) -> String:
	match degree:
		"crit_failure":
			return GameMessages.text("life", "degree_crit_failure")
		"failure":
			return GameMessages.text("life", "degree_failure")
		"success":
			return GameMessages.text("life", "degree_success")
		"crit_success":
			return GameMessages.text("life", "degree_crit_success")
	return ""


## The short name of an attribute on the check line ("STR", "Luck"); an unknown one is shown as it is.
static func attr_label(attr: String) -> String:
	match attr:
		"str":
			return GameMessages.text("life", "attr_str")
		"mag":
			return GameMessages.text("life", "attr_mag")
		"agi":
			return GameMessages.text("life", "attr_agi")
		"vit":
			return GameMessages.text("life", "attr_vit")
		"persuasion":
			return GameMessages.text("life", "attr_persuasion")
		"stealth":
			return GameMessages.text("life", "attr_stealth")
		"theft":
			return GameMessages.text("life", "attr_theft")
		"intimidation":
			return GameMessages.text("life", "attr_intimidation")
		"luck":
			return GameMessages.text("life", "attr_luck")
		"prophecy_strength":
			return GameMessages.text("life", "attr_prophecy_strength")
		"healing_power":
			return GameMessages.text("life", "attr_healing_power")
		"glamour_sight":
			return GameMessages.text("life", "attr_glamour_sight")
		"divine_magic_power":
			return GameMessages.text("life", "attr_divine_magic_power")
		"dark_magic_power":
			return GameMessages.text("life", "attr_dark_magic_power")
		"element_power":
			return GameMessages.text("life", "attr_element_power")
		"craft_quality":
			return GameMessages.text("life", "attr_craft_quality")
	return attr


const ATTR_IDS := ["str", "mag", "agi", "vit", "persuasion", "stealth", "theft", "intimidation", "luck", "prophecy_strength", "healing_power", "glamour_sight", "divine_magic_power", "dark_magic_power", "element_power", "craft_quality"]   # the checks an event may roll (their labels are in the catalog, attr_label)
const EFFECT_KEYS := ["text", "gold", "xp", "hp_pct", "potions", "add_trait", "remove_trait", "flag", "item", "echo", "fate", "years", "fight", "find", "defend", "gate", "relation", "defend_town", "aid_ally"]
const SEEN := "event_seen_"   # once-only events: generation they were last seen
const LAST := "event_last_"   # repeatable events: generation they last happened


# ---------------------------------------------------------------- content lookup

static func event_def(id: String) -> Dictionary:
	GameData.load_all()
	for e in GameData.events:
		if e["id"] == id:
			return e
	return {}


static func current(d: GameDynasty) -> Dictionary:
	if d.pending_event.is_empty():
		return {}
	return event_def(str(d.pending_event.get("id", "")))


## Replaces {heir}, {house}, {place}, {founder}, {generations} ("1,110 generations" since the
## founder) and {ancestor} in event text.
static func fill(d: GameDynasty, text: String) -> String:
	var place: Dictionary = GameWorld.place(str(d.pending_event.get("place", d.world.location)))
	var founder: String = str(d.history[0]["name"]) if not d.history.is_empty() else d.heir.full_name()
	if text.contains("{rival}") or text.contains("{reason}"):   # a rival house's raid (GameRaids)
		text = text.replace("{rival}", GameRivals.house_of_raid(d)).replace("{reason}", str(d.pending_event.get("reason", GameRivals.text("why_envy"))))
	if text.contains("{town}") or text.contains("{foe}"):   # a town of the house's (GameWatch)
		text = text.replace("{town}", str(d.pending_event.get("town", ""))).replace("{foe}", GameKingdom.sentence(str(d.pending_event.get("foe", ""))))
	if text.contains("{ask}"):   # what an ally asks for (GameLeague)
		text = text.replace("{ask}", GameLeague.ask_words(d))
	return text.replace("{heir}", d.heir.name).replace("{house}", d.dynasty_name).replace("{founder}", founder) \
		.replace("{generations}", GameAges.count(d.gen - 1, "generation")) \
		.replace("{place}", str(place.get("name", ""))).replace("{ancestor}", str(d.pending_event.get("ancestor", GameMessages.text("life", "your_forebears"))))


static func event_title(d: GameDynasty) -> String:
	return fill(d, str(current(d).get("title", "")))


static func event_text(d: GameDynasty) -> String:
	return fill(d, str(current(d).get("text", "")))


# ---------------------------------------------------------------- eligibility

static func place_matches(ev: Dictionary, place: Dictionary) -> bool:
	var w: Dictionary = ev.get("where", {})
	var types: Array = w.get("types", [])
	if not types.is_empty() and place.get("type", "") not in types:
		return false
	var biomes: Array = w.get("biomes", [])
	var own: Array = place.get("biomes", [])
	if not biomes.is_empty() and not biomes.any(func(b): return b in own):
		return false
	var places: Array = w.get("places", [])
	if not places.is_empty() and place.get("id", "") not in places:
		return false
	return true


static func is_eligible(d: GameDynasty, ev: Dictionary) -> bool:
	if ev.get("raid", false) or ev.get("kingdom", false):   # a raid or a town's trouble comes with the years (GameRaids, GameWatch), never while exploring
		return false
	if not place_matches(ev, d.world.here()):
		return false
	var r: Dictionary = ev.get("requires", {})
	var era := d.era_gen()
	if era < int(r.get("min_gen", 1)) or era > int(r.get("max_gen", 1000000)):
		return false
	if d.heir.level < int(r.get("min_level", 1)):
		return false
	for f in r.get("flags", []):
		if not d.flags.has(f):
			return false
	for f in r.get("not_flags", []):
		if d.flags.has(f):
			return false
	var need_traits: Array = r.get("traits", [])
	if not need_traits.is_empty() and not need_traits.any(func(t): return t in d.heir.all_traits()):
		return false
	var id: String = ev["id"]
	if ev.get("once", false):
		return not seen(d, ev)
	return int(d.flags.get(LAST + id, 0)) < d.gen   # repeatable events come at most once a generation


## A once-only event has happened in this Age (or ever, when it is "lasting").
static func seen(d: GameDynasty, ev: Dictionary) -> bool:
	var key := SEEN + str(ev["id"])
	if not d.flags.has(key):
		return false
	return ev.get("lasting", false) or GameAges.age_of(int(d.flags[key])) >= d.age_number()


static func eligible(d: GameDynasty) -> Array:
	GameData.load_all()
	return GameData.events.filter(func(e): return is_eligible(d, e))


static func pick_event(d: GameDynasty) -> Dictionary:
	var pool := eligible(d)
	if pool.is_empty():
		return {}
	var total := 0.0
	for e in pool:
		total += float(e.get("weight", 10))
	var roll := d.rng.randf() * total
	for e in pool:
		roll -= float(e.get("weight", 10))
		if roll < 0.0:
			return e
	return pool[pool.size() - 1]


## Opens an event for the living heir (also used by tests and tools to force one).
static func begin(d: GameDynasty, id: String, source: String = "explore") -> bool:
	var ev := event_def(id)
	if ev.is_empty() or d.state != "life":
		return false
	d.pending_event = {"id": id, "heir": d.heir.id, "place": d.world.location, "source": source, "stage": "choose"}
	if JSON.stringify(ev).contains("{ancestor}"):
		d.pending_event["ancestor"] = _ancestor_name(d)
	if ev.get("once", false):
		if d.flags.has(SEEN + id):
			d.flags[SEEN + id] = d.gen   # seen again in a later Age
		else:
			d.set_flag(SEEN + id)
	else:
		d.flags[LAST + id] = d.gen   # bookkeeping, not a story flag: no quest listens for it
	return true


static func _ancestor_name(d: GameDynasty) -> String:
	if d.history.is_empty():
		return GameMessages.text("life", "your_forebears")
	return str(d.history[d.rng.randi() % d.history.size()]["name"])


## A pending event left by an heir who has since died (or content that no longer exists) is dropped.
## One saved without a usable stage is still waiting for its choice, so the panel can always settle it.
static func drop_stale(d: GameDynasty) -> void:
	if d.pending_event.is_empty():
		return
	if int(d.pending_event.get("heir", -1)) != d.heir.id or current(d).is_empty() or GameWatch.stale(d) or GameLeague.stale(d):
		d.pending_event = {}
	elif stage(d) not in ["choose", "result"]:
		d.pending_event["stage"] = "choose"


static func dismiss(d: GameDynasty) -> void:
	d.pending_event = {}


static func stage(d: GameDynasty) -> String:
	return str(d.pending_event.get("stage", ""))


# ---------------------------------------------------------------- triggers

## The heir spends a year exploring the current place; may set d.pending_event.
static func explore(d: GameDynasty) -> Array:
	drop_stale(d)
	if d.state != "life":
		return []
	if d.has_pending_event():
		return ["%s must first settle the matter at hand: %s." % [d.heir.name, event_title(d)]]
	var h := d.heir
	var place := d.world.here()
	var ev: Dictionary = {}
	if d.rng.randf() < float(GameData.bal("event_explore_chance")):
		ev = pick_event(d)
	if ev.is_empty():
		var xp := int(round(float(GameData.bal("event_quiet_xp")) * GameData.xp_level_scale(h.level)))
		var msgs: Array = ["%s explores %s. Nothing stirs, but the land is better known for it (+%s XP)." % [h.name, place["name"], GameText.num(xp)]]
		if h.gain_xp(xp) > 0:
			msgs.append(GameMessages.text("life", "level_up_named", {"name": h.name, "level": GameText.num(h.level)}))
		return d._finish_time("explore", msgs)
	var span := d.years_for("explore")
	var out := d._finish_time("explore", [GameMessages.text("life", "spends_exploring", {"name": h.name, "span": GameMessages.text("life", "a_year" if span == 1 else "years_many", {"n": span}), "place": place["name"]})])
	if d.state == "life" and not d.has_pending_event():   # a raid that came with the year keeps its place
		begin(d, ev["id"], "explore")
		var m := GameMessages.text("life", "something_happens", {"title": event_title(d)})
		d._say(m)
		out.append(m)
	return out


## Something may happen on arriving in the wilds or a dungeon; may set d.pending_event.
static func on_arrive(d: GameDynasty, place_id: String) -> Array:
	drop_stale(d)
	if d.state != "life" or d.has_pending_event() or d.world.location != place_id:
		return []
	if GameWorld.place(place_id).get("type", "") not in GameData.bal("event_arrive_types"):
		return []
	if d.rng.randf() >= float(GameData.bal("event_arrive_chance")):
		return []
	var ev := pick_event(d)
	if ev.is_empty():
		return []
	begin(d, ev["id"], "arrive")
	var m := GameMessages.text("life", "on_the_way", {"place": GameWorld.place(place_id)["name"], "title": event_title(d)})
	d._say(m)
	return [m]


# ---------------------------------------------------------------- choices & requirements

static func _matches_kind(table: Dictionary, own: String, wanted: Array) -> bool:
	if own in wanted:
		return true
	for p in table.get(own, {}).get("parents", []):   # a hybrid counts as both parent kinds
		if p in wanted:
			return true
	return false


static func _owns(h: GameHeir, item: String) -> bool:
	return item in h.inventory or item in h.equipment.values()


static func _item_name(id: String) -> String:
	return str(GameItems.item_def(id).get("name", id))


## A field that holds one id or a list of them, as a list.
static func _ids(v: Variant) -> Array:
	return (v as Array) if v is Array else [str(v)]


static func gold_amount(d: GameDynasty, base: float) -> int:
	return int(round(base * GameData.enemy_scale(d.gen)))


static func _names(table: Dictionary, ids: Array) -> String:
	return GameMessages.text("life", "list_or").join(ids.map(func(x): return str(table.get(x, {}).get("name", x))))


## Whether the heir may take a choice: {ok, reason ("Requires: The Sight"), tag (what opened it)}.
## Gates in "requires" must all pass, or any one of them with "any": true.
static func choice_status(d: GameDynasty, c: Dictionary) -> Dictionary:
	var town := str(outcome_for(c, "always").get("defend_town", ""))   # what can be answered to a host before a town of the house's (GameWatch)
	if town != "":
		var no := GameWatch.choice_error(d, town)
		return {"ok": no == "", "reason": no, "tag": ""}
	var aid := str(outcome_for(c, "always").get("aid_ally", ""))   # what can be answered to an ally's envoy (GameLeague)
	if aid != "":
		var no := GameLeague.choice_error(d, aid)
		return {"ok": no == "", "reason": no, "tag": ""}
	var r: Dictionary = c.get("requires", {})
	if r.is_empty():
		return {"ok": true, "reason": "", "tag": ""}
	var h := d.heir
	var passed: Array = []   # tags of gates that passed
	var failed: Array = []   # reasons of gates that failed
	if r.has("traits"):
		var hit: Array = (r["traits"] as Array).filter(func(t): return t in h.all_traits())
		if hit.is_empty():
			failed.append(GameMessages.text("life", "list_or").join((r["traits"] as Array).map(func(t): return GameData.trait_name(t))))
		else:
			passed.append(GameData.trait_name(hit[0]))
	if r.has("race"):
		if _matches_kind(GameData.races, h.race_id, r["race"]):
			passed.append(h.race()["name"])
		else:
			failed.append(_names(GameData.races, r["race"]))
	if r.has("class"):
		if _matches_kind(GameData.classes, h.class_id, r["class"]):
			passed.append(h.cls()["name"])
		else:
			failed.append(_names(GameData.classes, r["class"]))
	if r.has("item"):
		var items := _ids(r["item"])
		var held: Array = items.filter(func(it): return _owns(h, it))
		if held.is_empty():
			failed.append(GameMessages.text("life", "list_or").join(items.map(func(it): return _item_name(it))))
		else:
			passed.append(_item_name(held[0]))
	if r.has("flag"):
		if d.flags.has(r["flag"]):
			passed.append("")
		else:
			failed.append(str(r["flag"]).capitalize())
	if r.has("min_level"):
		if h.level >= int(r["min_level"]):
			passed.append("")
		else:
			failed.append("level %d" % int(r["min_level"]))
	if r.has("min_gold"):
		var cost := gold_amount(d, float(r["min_gold"]))
		if h.gold >= cost:
			passed.append("")
		else:
			failed.append(GameMessages.text("life", "gold_amount", {"amount": GameText.num(cost)}))
	var ok: bool = failed.is_empty() or (r.get("any", false) and not passed.is_empty())
	var tags: Array = passed.filter(func(t): return t != "")
	var tag: String = tags[0] if not tags.is_empty() else ""
	if ok:
		return {"ok": true, "reason": "", "tag": tag}
	var why: String = r.get("reason", GameMessages.text("life", "requires_prefix") + (GameMessages.text("life", "list_or") if r.get("any", false) else GameMessages.text("life", "list_comma")).join(failed))
	return {"ok": false, "reason": fill(d, why), "tag": ""}


## The button text for choice `i` of the pending event, e.g. "Climb the cliff  [AGI vs DC 15: +9, 70%]".
static func choice_label(d: GameDynasty, i: int) -> String:
	var c: Dictionary = current(d)["choices"][i]
	var st := choice_status(d, c)
	var text := fill(d, str(c["text"]))
	if not st["ok"]:
		return "%s  (%s)" % [text, st["reason"]]
	if st["tag"] != "":
		text = "[%s] %s" % [st["tag"], text]
	var extra: Array = []
	if c.get("requires", {}).has("min_gold"):
		extra.append(GameMessages.text("life", "gold_amount", {"amount": GameText.num(gold_amount(d, float(c["requires"]["min_gold"])))}))
	if c.has("check"):
		extra.append(check_text(d, c["check"]))
	else:
		var o := outcome_for(c, "always")
		var years := int(o.get("years", 0))
		if years > 0:
			extra.append(GameMessages.text("life", "years_one" if years == 1 else "years_many", {"n": years}))
		if o.has("fight"):
			extra.append(GameMessages.text("life", "battle_label"))
		if o.has("defend_town"):
			extra.append(GameWatch.choice_note(d, str(o["defend_town"])))
		if o.has("aid_ally"):
			extra.append(GameLeague.choice_note(d, str(o["aid_ally"])))
	return text if extra.is_empty() else GameMessages.text("life", "choice_extra", {"text": text, "extra": GameMessages.text("life", "list_comma").join(extra)})


## Hover text: how the bonus is made up and the odds of each degree.
static func choice_tooltip(d: GameDynasty, i: int) -> String:
	var c: Dictionary = current(d)["choices"][i]
	var st := choice_status(d, c)
	if not st["ok"]:
		return st["reason"]
	if not c.has("check"):
		return GameMessages.text("life", "no_roll")
	var lines: Array = []
	for p in check_parts(d, c["check"]):
		lines.append(GameMessages.text("life", "check_part", {"name": p[0], "value": "%+d" % int(p[1])}))
	lines.append(GameMessages.text("life", "difficulty", {"dc": int(check_dc(d, c["check"]))}))
	var odds := degree_odds(d, c["check"])
	for k in [3, 2, 1, 0]:
		lines.append(GameMessages.text("life", "odds_line", {"degree": degree_label(DEGREES[k]), "pct": int(round(odds[k] * 100.0))}))
	return "\n".join(lines)


# ---------------------------------------------------------------- checks

## Proficiency grows by event_proficiency_step with each doubling of level (step 1: +1 at level 1,
## +5 at 31, +12 at 5000, +16 at the cap).
static func proficiency(level: int) -> int:
	var n := maxi(1, level + 1)
	var doublings := 0
	while n > 1:
		n >>= 1
		doublings += 1
	return int(GameData.bal("event_proficiency_step")) * doublings


## Attribute part of a check: a stat relative to the heir's best stat, or a skill from traits and gear.
static func attr_bonus(h: GameHeir, attr: String) -> int:
	if attr in GameHeir.STATS:
		var best := 1.0
		for s in GameHeir.STATS:
			best = maxf(best, h.stat(s))
		return int(round(float(GameData.bal("event_stat_bonus_max")) * h.stat(attr) / best))
	var cap := float(GameData.bal("event_skill_bonus_cap"))
	return int(round(clampf(h.trait_total(attr) * float(GameData.bal("event_skill_bonus_mult")), -cap, cap)))


static func _bonus_applies(h: GameHeir, b: Dictionary) -> String:
	if b.has("race") and _matches_kind(GameData.races, h.race_id, [b["race"]]):
		return str(GameData.races[b["race"]]["name"])
	if b.has("class") and _matches_kind(GameData.classes, h.class_id, [b["class"]]):
		return str(GameData.classes[b["class"]]["name"])
	if b.has("trait") and b["trait"] in h.all_traits():
		return GameData.trait_name(b["trait"])
	return ""


## [[label, value], ...] making up the bonus of a check.
static func check_parts(d: GameDynasty, check: Dictionary) -> Array:
	var h := d.heir
	var attr: String = check["attr"]
	var parts: Array = [[GameMessages.text("life", "proficiency_level", {"level": GameText.num(h.level)}), proficiency(h.level)], [attr_label(attr), attr_bonus(h, attr)]]
	for b in check.get("bonus_if", []):
		var who := _bonus_applies(h, b)
		if who != "":
			parts.append([who, int(b["value"])])
	return parts


static func check_bonus(d: GameDynasty, check: Dictionary) -> int:
	var total := 0
	for p in check_parts(d, check):
		total += int(p[1])
	return total


## The authored DC, raised in dangerous places and lowered in safe ones.
static func check_dc(d: GameDynasty, check: Dictionary) -> int:
	var place: Dictionary = GameWorld.place(str(d.pending_event.get("place", d.world.location)))
	var danger := float(place.get("danger", 1.0))
	return int(check["dc"]) + int(round(snappedf((danger - 1.0) * float(GameData.bal("event_dc_per_danger")), 0.001)))


## Degree index (0 crit failure .. 3 crit success) of a d20 roll; a natural 20 / 1 moves it one step.
static func degree_index(die: int, total: int, dc: int) -> int:
	var margin := int(GameData.bal("event_crit_margin"))
	var deg := 0
	if total >= dc + margin:
		deg = 3
	elif total >= dc:
		deg = 2
	elif total > dc - margin:
		deg = 1
	if die == 20:
		deg = mini(3, deg + 1)
	elif die == 1:
		deg = maxi(0, deg - 1)
	return deg


## Chance of each degree, indexed like DEGREES.
static func degree_odds(d: GameDynasty, check: Dictionary) -> Array:
	var bonus := check_bonus(d, check)
	var dc := check_dc(d, check)
	var odds := [0.0, 0.0, 0.0, 0.0]
	for die in range(1, 21):
		odds[degree_index(die, die + bonus, dc)] += 0.05
	return odds


static func success_chance(d: GameDynasty, check: Dictionary) -> float:
	var odds := degree_odds(d, check)
	return clampf(float(odds[2]) + float(odds[3]), 0.0, 1.0)


static func check_text(d: GameDynasty, check: Dictionary) -> String:
	return GameMessages.text("life", "check_text", {"attr": attr_label(check["attr"]), "dc": int(check_dc(d, check)), "bonus": "%+d" % int(check_bonus(d, check)), "chance": int(round(success_chance(d, check) * 100.0))})


## "d20 (14) +9 = 23 vs DC 15: Success" for a stored roll, noting a natural 1 or 20 that moved the result.
static func roll_text(roll: Dictionary) -> String:
	if roll.is_empty():
		return ""
	var die := int(roll["die"])
	var s := GameMessages.text("life", "roll_text", {"die": die, "bonus": "%+d" % int(roll["bonus"]), "total": int(roll["total"]), "dc": int(roll["dc"]), "degree": degree_label(roll["degree"])})
	if (die == 1 or die == 20) and degree_index(10, int(roll["total"]), int(roll["dc"])) != DEGREES.find(roll["degree"]):
		s += GameMessages.text("life", "natural", {"die": die})
	return s


# ---------------------------------------------------------------- resolution

## The outcome for a degree; a missing critical falls back to the plain one, then to "always".
static func outcome_for(c: Dictionary, degree: String) -> Dictionary:
	var o: Dictionary = c.get("outcomes", {})
	for k in [degree, {"crit_success": "success", "crit_failure": "failure"}.get(degree, degree), "always"]:
		if o.has(k):
			return o[k]
	return {}


## Resolve the pending event with the chosen option. Returns the messages (also written to the journal).
static func resolve(d: GameDynasty, choice: int) -> Array:
	return _resolve(d, choice, "")


## Like resolve, but with the degree fixed instead of rolled (tests and tools).
static func resolve_as(d: GameDynasty, choice: int, degree: String) -> Array:
	return _resolve(d, choice, degree)


static func _resolve(d: GameDynasty, choice: int, forced: String) -> Array:
	drop_stale(d)
	if d.state != "life" or stage(d) != "choose":
		return []
	var ev := current(d)
	var choices: Array = ev["choices"]
	if choice < 0 or choice >= choices.size():
		return []
	var c: Dictionary = choices[choice]
	if not choice_status(d, c)["ok"]:
		return []
	var roll: Dictionary = {}
	var degree := "always"
	if c.has("check"):
		var bonus := check_bonus(d, c["check"])
		var dc := check_dc(d, c["check"])
		var die := d.rng.randi_range(1, 20)
		if forced != "":   # show a die that gives the forced degree, when one can
			for k in range(1, 21):
				if DEGREES[degree_index(k, k + bonus, dc)] == forced:
					die = k
					break
		degree = DEGREES[degree_index(die, die + bonus, dc)] if forced == "" else forced
		roll = {"attr": c["check"]["attr"], "die": die, "bonus": bonus, "total": die + bonus, "dc": dc, "degree": degree}
	var outcome := outcome_for(c, degree)
	var text := fill(d, str(outcome.get("text", "")))
	var head := "%s - %s" % [event_title(d), fill(d, str(c["text"]))]
	if not roll.is_empty():
		head += GameMessages.text("life", "head_roll", {"attr": attr_label(roll["attr"]), "roll": roll_text(roll)})
	var msgs: Array = [GameMessages.text("life", "sentence", {"text": head})]
	if text != "":
		msgs.append(text)
	var fx := _apply(d, ev, outcome, msgs)
	var years := int(outcome.get("years", 0))
	if years > 0:
		fx.append({"t": GameMessages.text("life", "years_pass_one" if years == 1 else "years_pass_many", {"n": years}), "k": "bad"})
		msgs = d._pass_years(float(years), msgs)
	else:
		for m in msgs:
			d._say(m)
	var fight_names: Array = []
	if str(outcome.get("defend_town", "")) == "lead":   # the heir rides to a town of the house's and stands before it (GameWatch)
		var h := GameKingdom.holding(d, GameWatch.waiting(d))
		var ride := GameWatch.ride(d, h)
		if ride > 0.0:
			d.pending_event["riding"] = true
			fx.append({"t": GameWatch.text("lead_ride", {"time": GameWatch.ride_words(d, h)}), "k": "info"})
			msgs.append_array(d.pass_time(ride))
		fight_names = GameWatch.begin_fight(d)
		if not fight_names.is_empty():
			fx.append({"t": GameMessages.text("life", "battle_names", {"names": GameMessages.text("life", "list_comma").join(fight_names)}), "k": "bad"})
	if str(outcome.get("aid_ally", "")) == "ride":   # the heir rides to the ally that called (GameLeague)
		var ride := GameWatch.ride(d, GameLeague.pact(d, GameLeague.waiting(d)))
		if ride > 0.0:
			d.pending_event["riding"] = true
			fx.append({"t": GameLeague.choice_note(d, "ride"), "k": "info"})
			msgs.append_array(d.pass_time(ride))
		fight_names = GameLeague.begin_fight(d)
		if not fight_names.is_empty():
			fx.append({"t": GameMessages.text("life", "battle_names", {"names": GameMessages.text("life", "list_comma").join(fight_names)}), "k": "bad"})
	if d.state == "life" and outcome.has("fight"):
		var foes := _build_foes(d, outcome["fight"])
		d._begin_battle(foes, "event")
		fight_names = foes.map(func(e): return e["name"])
		fx.append({"t": GameMessages.text("life", "battle_names", {"names": GameMessages.text("life", "list_comma").join(fight_names)}), "k": "bad"})
	if d.state != "life":
		fx.append({"t": GameMessages.text("life", "story_ends", {"name": d.heir.name}), "k": "bad"})
	d.pending_event["stage"] = "result"
	d.pending_event["result"] = {
		"choice": choice, "choice_text": fill(d, str(c["text"])), "roll": roll, "degree": degree,
		"text": text, "effects": fx, "fight": fight_names,
	}
	return msgs


## Applies an outcome's immediate effects; returns [{t: text, k: good|bad|info}] for the panel and
## appends journal lines to `msgs`. Years and fights are handled by the caller.
## The kind of an echo as the effects list names it.
static func _echo_kind_label(kind: String) -> String:
	match kind:
		"glory":
			return GameMessages.text("life", "glory_kind")
		"infamy":
			return GameMessages.text("life", "infamy_kind")
	return kind.capitalize()


static func _apply(d: GameDynasty, ev: Dictionary, o: Dictionary, msgs: Array) -> Array:
	var h := d.heir
	var fx: Array = []
	var level_up := ""
	if o.has("gold"):
		var g := gold_amount(d, float(o["gold"]))
		if g < 0:
			var guarded := -GameRanch.guarded_loss(d, -g)   # the ranch's guards turn some of it away (none, none turned)
			if guarded != g:
				fx.append({"t": GameRanch.text("guard_saved", {"gold": GameText.num(guarded - g)}), "k": "good"})
			g = -mini(-guarded, h.gold)
		h.gold += g
		if g != 0:
			fx.append({"t": GameMessages.text("life", "gold_amount", {"amount": GameText.signed(g)}), "k": "good" if g > 0 else "bad"})
	if o.has("defend"):   # the heir trusts the guards (see GameRaids.defend)
		for l in GameRaids.defend(d, str(o["defend"])):
			msgs.append(str(l["t"]))
			fx.append(l)
	if o.has("defend_town"):   # a host before a town of the house's: the watch is trusted, or it is paid (GameWatch; leading comes after the ride)
		for l in GameWatch.answer(d, str(o["defend_town"])):
			msgs.append(str(l["t"]))
			fx.append(l)
	if o.has("aid_ally"):   # an ally's envoy is answered (GameLeague; the fight comes after the ride)
		for l in GameLeague.answer(d, str(o["aid_ally"])):
			msgs.append(str(l["t"]))
			fx.append(l)
	if o.has("relation") and str(d.pending_event.get("rival", "")) != "":   # how the rival house that raids takes it (GameRivals)
		fx.append_array(GameRivals.shift(d, str(d.pending_event["rival"]), int(o["relation"]), "blood" if int(o["relation"]) < 0 else ""))
		if o.has("fight"):
			GameFamilyDrama.ride_out(d, str(d.pending_event["rival"]))
	if o.has("find"):   # young taken in: the choice's own check was the roll (see GameFinding.take)
		for line in GameFinding.take(d, o["find"].get("species", []), "event_" + str(ev.get("id", ""))):
			msgs.append(line)
			fx.append({"t": line, "k": "good"})
	if o.has("xp"):
		var xp := int(round(float(o["xp"]) * GameData.xp_level_scale(h.level)))
		fx.append({"t": "%s XP" % GameText.signed(xp), "k": "good"})
		if h.gain_xp(xp) > 0:
			fx.append({"t": GameMessages.text("life", "level_up_fx", {"level": GameText.num(h.level)}), "k": "good", "level": true})
			level_up = GameMessages.text("life", "level_up_named", {"name": h.name, "level": GameText.num(h.level)})
	if o.has("hp_pct"):
		var before := h.hp
		h.hp = clampi(h.hp + int(round(float(h.max_hp()) * float(o["hp_pct"]))), 1, h.max_hp())   # events wound, never kill
		if h.hp > before:
			fx.append({"t": GameMessages.text("life", "recovered_hp", {"amount": GameText.num(h.hp - before)}), "k": "good"})
		elif h.hp < before:
			fx.append({"t": GameMessages.text("life", "lost_hp", {"amount": GameText.num(before - h.hp)}), "k": "bad"})
	if o.has("potions"):
		h.potions += int(o["potions"])
		fx.append({"t": GameMessages.text("life", "potions_one" if int(o["potions"]) == 1 else "potions_many", {"n": int(o["potions"])}), "k": "good"})
	if o.has("add_trait"):
		var t: String = o["add_trait"]
		if d._add_trait(h, t):
			fx.append({"t": GameMessages.text("life", "trait_gained", {"trait": GameData.trait_name(t)}), "k": "bad" if is_harmful_trait(t) else "good"})
	if o.has("remove_trait"):
		for t in _ids(o["remove_trait"]):   # the first listed trait the heir has
			if t in h.traits:
				h.traits.erase(t)
				h.lifespan = h.compute_lifespan()
				fx.append({"t": GameMessages.text("life", "trait_lost", {"trait": GameData.trait_name(t)}), "k": "good" if is_harmful_trait(t) else "bad"})
				break
	var notes: Array = []   # quest lines a flag completes; they follow this outcome's own lines
	if o.has("flag"):
		d.set_flag(o["flag"], notes)
	if o.has("item"):
		var item: String = o["item"]
		if _owns(h, item):
			var g := maxi(1, int(round(float(GameItems.item_def(item).get("price", 0)) * GameData.enemy_scale(d.gen) * float(GameData.bal("event_duplicate_item_gold")))))
			h.gold += g
			fx.append({"t": GameMessages.text("life", "already_owned", {"item": _item_name(item), "gold": GameText.num(g)}), "k": "good"})
		else:
			d.give_item(item)
			fx.append({"t": GameMessages.text("life", "received_event_item", {"item": _item_name(item)}), "k": "good"})
	if o.has("gate"):   # a way between the worlds opens (GameRealms.open_gate; once, and told once)
		var gate_line := GameRealms.open_gate(d, str(o["gate"]))
		if gate_line != "":
			msgs.append(gate_line)
			fx.append({"t": gate_line, "k": "good"})
	if o.has("echo"):
		var e: Dictionary = o["echo"]
		var etext := fill(d, str(e["text"]))
		d._add_echo(e["kind"], "event_" + str(ev["id"]), etext, float(e["strength"]))
		fx.append({"t": GameMessages.text("life", "echo_line", {"kind": _echo_kind_label(str(e["kind"])), "text": etext}), "k": "good" if e["kind"] == "glory" else "bad"})
	if o.has("fate"):
		var before := h.fate_value
		h.fate_value = snappedf(clampf(h.fate_value + float(o["fate"]), float(GameData.bal("fate_min")), float(GameData.bal("fate_max"))), GameFate.STEP)
		var delta := h.fate_value - before
		if absf(delta) > 0.00005:
			fx.append({"t": GameMessages.text("life", "fate_value", {"change": "%+.1f" % (delta * 100.0)}), "k": "good" if delta < 0.0 else "bad"})   # lower is kinder
	var summary: Array = fx.filter(func(f): return not f.has("level")).map(func(f): return f["t"])
	if not summary.is_empty():
		msgs.append(GameMessages.text("life", "sentence", {"text": GameMessages.text("life", "list_comma").join(summary)}))
	if level_up != "":
		msgs.append(level_up)
	msgs.append_array(notes)
	return fx


static func is_harmful_trait(id: String) -> bool:
	var def := GameData.trait_def(id)
	return def.get("category", "") == "curse" or float(def.get("fate_modifier", 0.0)) > 0.0


## The level the foes of an event's fight have, now.
static func fight_level(d: GameDynasty, f: Dictionary) -> int:
	return maxi(1, int(round(float(d.heir.level) * float(f.get("level", 1.0)) * float(d.world.here().get("danger", 1.0)))))


## Foes for an event fight, built like hunt foes. A creature that does not roam in this era (or
## "local") is replaced by one that lives here now.
static func _build_foes(d: GameDynasty, f: Dictionary) -> Array:
	var level := fight_level(d, f)
	var power := float(f.get("power", GameData.bal("event_fight_power")))
	var reward := float(f.get("reward", GameData.bal("event_fight_reward")))
	var foes: Array = []
	for id in f.get("foes", ["local"]):
		foes.append(d._make_enemy(_creature_for(d, str(id)), power, reward, level))
	return foes


static func _in_era(d: GameDynasty, c: Dictionary) -> bool:
	var era := d.era_gen()
	return not c.get("boss", false) and not c.get("farm", false) and not c.get("sea", false) and not c.get("deep", false) and not c.get("under", false) and int(c["min_gen"]) <= era and era <= int(c["max_gen"])


static func _creature_for(d: GameDynasty, id: String) -> Dictionary:
	for c in GameData.creatures:
		if c["id"] == id and _in_era(d, c):
			return c
	var era := GameData.creatures.filter(func(c): return _in_era(d, c))
	if era.is_empty():
		era = GameSpawn.wild()
	var biomes: Array = d.world.here().get("biomes", [])
	var local := era.filter(func(c): return (c.get("biomes", []) as Array).any(func(b): return b in biomes))
	var pool: Array = local if not local.is_empty() else era
	return pool[d.rng.randi() % pool.size()]


# ---------------------------------------------------------------- autopilot

static func bot_wants_explore(d: GameDynasty) -> bool:
	var h := d.heir
	if d.state != "life" or d.has_pending_event() or d.world.is_town() or float(h.hp) < float(h.max_hp()) * 0.7:
		return false
	var key := "%d:%d:%d:%d" % [h.id, h.level, h.battles_won, int(h.age * 4.0)]
	return posmod(key.hash(), int(GameData.bal("event_bot_explore_every"))) == 0


## Picks the open choice with the best expected value, settles the event and fights any battle.
static func bot_resolve(d: GameDynasty) -> void:
	drop_stale(d)
	if not d.has_pending_event():
		return
	if stage(d) == "choose":
		var best := -1
		var best_v := -INF
		var choices: Array = current(d)["choices"]
		for i in choices.size():
			if not choice_status(d, choices[i])["ok"]:
				continue
			var v := choice_value(d, choices[i])
			if v > best_v:
				best_v = v
				best = i
		if best >= 0:
			resolve(d, best)
	dismiss(d)
	if d.battle != null:
		GameBot.fight(d)


static func choice_value(d: GameDynasty, c: Dictionary) -> float:
	if not c.has("check"):
		return outcome_value(d, outcome_for(c, "always"))
	var odds := degree_odds(d, c["check"])
	var v := 0.0
	for k in 4:
		v += float(odds[k]) * outcome_value(d, outcome_for(c, DEGREES[k]))
	return v


## Rough worth of an outcome to the autopilot, in "XP-like" points.
static func outcome_value(d: GameDynasty, o: Dictionary) -> float:
	var h := d.heir
	var v := float(o.get("xp", 0)) + float(o.get("gold", 0)) * 0.5 + float(o.get("hp_pct", 0.0)) * 100.0
	v += float(o.get("potions", 0)) * 8.0 - float(o.get("years", 0)) * 15.0 - float(o.get("fate", 0.0)) * 2000.0
	if o.has("item"):
		v += 30.0
	if o.has("add_trait") and o["add_trait"] not in h.traits:
		v += -150.0 if is_harmful_trait(o["add_trait"]) else 50.0
	if o.has("remove_trait"):
		for t in _ids(o["remove_trait"]):
			if t in h.traits:
				v += 80.0 if is_harmful_trait(t) else -50.0
				break
	if o.has("echo"):
		v += float(o["echo"]["strength"]) * (200.0 if o["echo"]["kind"] == "glory" else -200.0)
	if str(o.get("defend_town", "")) == "trust":   # the autopilot leaves a town to its watch
		v += 100.0
	if str(o.get("aid_ally", "")) in ["gold", "goods"]:   # and keeps its word from home, when it can
		v += 50.0
	if o.has("fight"):
		v += 10.0 if float(h.hp) >= float(h.max_hp()) * 0.75 else -80.0
	return v


# ---------------------------------------------------------------- content checks

## Problems with the event data (unknown ids, missing outcomes, events nobody can leave). Empty = fine.
static func validate() -> Array:
	GameData.load_all()
	var errs: Array = []
	var ids := {}
	var biomes := {}
	var place_ids := {}
	for l in GameData.world["locations"]:
		place_ids[l["id"]] = true
		for b in l.get("biomes", []):
			biomes[b] = true
	var creature_ids := {"local": true}
	for c in GameData.creatures:
		if not c.get("boss", false) and not c.get("farm", false) and not c.get("sea", false) and not c.get("deep", false) and not c.get("under", false):
			creature_ids[c["id"]] = true
	var settable := content_flags()
	for ev in GameData.events:
		var id: String = ev.get("id", "?")
		if ids.has(id):
			errs.append("%s: duplicate id" % id)
		ids[id] = true
		for k in ["title", "text"]:
			if str(ev.get(k, "")) == "":
				errs.append("%s: missing %s" % [id, k])
		if float(ev.get("weight", 10)) <= 0.0:
			errs.append("%s: weight must be positive" % id)
		if ev.has("once") and not ev["once"] is bool:
			errs.append("%s: once must be true or false" % id)
		if ev.has("lasting") and not (ev["lasting"] is bool and ev.get("once", false)):
			errs.append("%s: lasting must be true or false, on a once-only event" % id)
		var er: Dictionary = ev.get("requires", {})
		if int(er.get("min_gen", 1)) > int(er.get("max_gen", 1000000)):
			errs.append("%s: min_gen above max_gen" % id)
		for f in er.get("flags", []):
			if not settable.has(f):
				errs.append("%s: requires flag %s, which nothing sets" % [id, f])
		var w: Dictionary = ev.get("where", {})
		for t in w.get("types", []):
			if t not in ["town", "wilds", "dungeon"]:
				errs.append("%s: unknown place type %s" % [id, t])
		for b in w.get("biomes", []):
			if not biomes.has(b):
				errs.append("%s: unknown biome %s" % [id, b])
		for p in w.get("places", []):
			if not place_ids.has(p):
				errs.append("%s: unknown place %s" % [id, p])
		if not GameData.world["locations"].any(func(l): return place_matches(ev, l)):
			errs.append("%s: matches no place" % id)
		for t in ev.get("requires", {}).get("traits", []):
			if not GameData.traits.has(t):
				errs.append("%s: unknown trait %s" % [id, t])
		var choices: Array = ev.get("choices", [])
		if choices.size() < 2 or choices.size() > 4:
			errs.append("%s: needs 2-4 choices" % id)
		if not choices.any(func(c): return c.get("requires", {}).is_empty()):
			errs.append("%s: no choice is open to everyone" % id)
		for c in choices:
			var where := "%s/%s" % [id, c.get("text", "?")]
			var r: Dictionary = c.get("requires", {})
			for t in r.get("traits", []):
				if not GameData.traits.has(t):
					errs.append("%s: unknown trait %s" % [where, t])
			for x in r.get("race", []):
				if not GameData.races.has(x):
					errs.append("%s: unknown race %s" % [where, x])
			for x in r.get("class", []):
				if not GameData.classes.has(x):
					errs.append("%s: unknown class %s" % [where, x])
			for x in (_ids(r["item"]) if r.has("item") else []):
				if not GameData.items.has(x):
					errs.append("%s: unknown item %s" % [where, x])
			if r.has("flag"):
				if not settable.has(r["flag"]):
					errs.append("%s: requires flag %s, which nothing sets" % [where, r["flag"]])
				if not r.has("reason"):
					errs.append("%s: a flag gate needs a reason the player can read" % where)
			var outs: Dictionary = c.get("outcomes", {})
			if c.has("check"):
				var ch: Dictionary = c["check"]
				if not ATTR_IDS.has(ch.get("attr", "")):
					errs.append("%s: unknown check attribute %s" % [where, ch.get("attr", "")])
				if not ch.has("dc"):
					errs.append("%s: check without dc" % where)
				for b in ch.get("bonus_if", []):
					if b.has("race") and not GameData.races.has(b["race"]):
						errs.append("%s: bonus for unknown race %s" % [where, b["race"]])
					if b.has("class") and not GameData.classes.has(b["class"]):
						errs.append("%s: bonus for unknown class %s" % [where, b["class"]])
					if b.has("trait") and not GameData.traits.has(b["trait"]):
						errs.append("%s: bonus for unknown trait %s" % [where, b["trait"]])
					if not b.has("value") or not (b.has("race") or b.has("class") or b.has("trait")):
						errs.append("%s: bonus_if needs race/class/trait and value" % where)
				if not (outs.has("success") and outs.has("failure")):
					errs.append("%s: check needs success and failure outcomes" % where)
			elif not outs.has("always"):
				errs.append("%s: needs an always outcome" % where)
			for k in outs:
				if k not in DEGREES and k != "always":
					errs.append("%s: unknown outcome %s" % [where, k])
				var o: Dictionary = outs[k]
				for key in o:
					if key not in EFFECT_KEYS:
						errs.append("%s/%s: unknown effect %s" % [where, k, key])
				if str(o.get("text", "")) == "":
					errs.append("%s/%s: outcome without text" % [where, k])
				for t in (_ids(o["add_trait"]) if o.has("add_trait") else []) + (_ids(o["remove_trait"]) if o.has("remove_trait") else []):
					if not GameData.traits.has(t):
						errs.append("%s/%s: unknown trait %s" % [where, k, t])
				if o.has("add_trait") and o["add_trait"] is Array:
					errs.append("%s/%s: add_trait takes one trait" % [where, k])
				if o.has("item") and not GameData.items.has(o["item"]):
					errs.append("%s/%s: unknown item %s" % [where, k, o["item"]])
				if o.has("echo") and o["echo"].get("kind", "") not in ["glory", "infamy"]:
					errs.append("%s/%s: echo kind must be glory or infamy" % [where, k])
				if o.has("fight"):
					for f in o["fight"].get("foes", []):
						if not creature_ids.has(f):
							errs.append("%s/%s: unknown or boss creature %s" % [where, k, f])
				if o.has("gate") and not GameRealms.gateable(str(o["gate"])):
					errs.append("%s/%s: gate names '%s', which is not a realm with a gate" % [where, k, o["gate"]])
				if o.has("defend") and not GameRaids.data()["kinds"].has(str(o["defend"])):
					errs.append("%s/%s: defend names '%s', which is not a kind of raid" % [where, k, o["defend"]])
				if o.has("defend_town") and (str(o["defend_town"]) not in GameWatch.HOWS or not ev.get("kingdom", false) or k != "always"):
					errs.append("%s/%s: defend_town is trust, lead or pay, always, on an event marked kingdom" % [where, k])
				if o.has("aid_ally") and (str(o["aid_ally"]) not in GameLeague.HOWS or not ev.get("kingdom", false) or k != "always"):
					errs.append("%s/%s: aid_ally is gold, goods, ride or refuse, always, on an event marked kingdom" % [where, k])
				if o.has("relation") and (not GameLoad.is_num(o["relation"]) or not ev.get("raid", false)):
					errs.append("%s/%s: relation is a number, on a rival house's raid" % [where, k])
				if o.has("find"):
					var sp: Variant = o["find"].get("species") if typeof(o["find"]) == TYPE_DICTIONARY else null
					if typeof(sp) != TYPE_ARRAY or (sp as Array).is_empty():
						errs.append("%s/%s: find needs a list of species" % [where, k])
					else:
						for f in sp:
							if GameBirth.born(str(f)) == "none" or GameCombat.creature_def(str(f)).get("boss", false):
								errs.append("%s/%s: find names '%s', which is not a born creature that is not a legend" % [where, k, f])
	return errs


## Every story flag some content can set: event outcomes, once-events being seen, and any "flag"
## field in quest data.
static func content_flags() -> Dictionary:
	GameData.load_all()
	var out := {}
	for ev in GameData.events:
		if ev.get("once", false):
			out[SEEN + str(ev.get("id", ""))] = true
		for c in ev.get("choices", []):
			for o in c.get("outcomes", {}).values():
				if o.has("flag"):
					out[o["flag"]] = true
	_collect_flags(GameData.quests, out)
	out[str(GameFinding.setting("found_flag"))] = true   # set by the first creature the house takes in
	return out


static func _collect_flags(v: Variant, out: Dictionary) -> void:
	if v is Dictionary:
		for k in v:
			if str(k).contains("flag") and (v[k] is String or v[k] is Array):
				for f in _ids(v[k]):
					out[str(f)] = true
			_collect_flags(v[k], out)
	elif v is Array:
		for x in v:
			_collect_flags(x, out)
