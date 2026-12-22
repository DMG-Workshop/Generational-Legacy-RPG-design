## Rival families (roadmap item 30; data/dynasty/rivals.json). Other houses share the world with the dynasty and race it for legends,
## towns and a guild, take board notices, and meet the heir in the towns. Everything about a rival (name, head, focus, what it chases in
## an Age, when it claims it, where it stands on a day) is a pure function of the dynasty's seed, the generation and the day, worked out
## with keyed hashes. A rival never draws a die from the dynasty's own dice, so no fight, hunt or save changes with rivals about; only the
## screens ask (the goals panel, the board and the open world's greeting), so the autopilot and the golden scenarios meet none.
## The one saved piece is `GameDynasty.rival_log` ({met: {rival: n}, seen: {rival: span}, beat: n}), saved only once something is in it.
## **How a house feels** (`relation`, -100 to 100; houses founded since GameRaids.RULES_GEN): a kept feeling (`feel`, with the last hurt in
## `why`) that beating it to a notice or a goal sours, a gift or a settled raid mends and the years ease, plus envy of a greater house and
## a marriage's bond. At `raid_below` it may raid the home (GameRaids, `threat` and `raided` in the log).
class_name GameRivals
extends RefCounted

const PATH := "res://data/dynasty/rivals.json"
const FOCI := ["legends", "towns", "guild"]
const REASONS := ["notice", "goal", "blood"]   # what a house may hold against the family (its words: `why_<reason>`)

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _h(parts: Array) -> int:
	return absi(hash(parts))


# ---------------------------------------------------------------- who they are

## The rival houses' ids, "r1", "r2", ...
static func ids() -> Array:
	var out: Array = []
	for i in int(setting("count")):
		out.append("r%d" % (i + 1))
	return out


static func _index(id: String) -> int:
	return maxi(0, int(id.substr(1)) - 1)


## The rival's surname: never the dynasty's own and never another rival's.
static func surname(d: GameDynasty, id: String) -> String:
	var names: Array = GameData.names["surnames"]
	var taken: Array = [d.dynasty_name]
	var pick := ""
	for i in _index(id) + 1:
		var start := _h([d.seed_value, "rs", i])
		pick = ""
		for j in names.size():
			var s := str(names[(start + j) % names.size()])
			if s not in taken:
				pick = s
				break
		taken.append(pick)
	return pick


static func house_name(d: GameDynasty, id: String) -> String:
	return text("house", {"surname": surname(d, id)})


## What the house races for: legends, towns or a guild.
static func focus(d: GameDynasty, id: String) -> String:
	var foci: Array = setting("foci")
	return str(foci[(_h([d.seed_value, "rf"]) + _index(id)) % foci.size()])


## The head of the house in this generation: {given, surname, epithet, name}. A new head every `heads_change` generations.
static func head(d: GameDynasty, id: String) -> Dictionary:
	var period := int(floor(float(maxi(1, d.gen) - 1) / float(maxi(1, int(setting("heads_change"))))))
	var given: Array = GameData.names["given"]
	var epithets: Array = GameData.names["epithets"]
	var g := str(given[_h([d.seed_value, "rh", _index(id), period]) % given.size()])
	var e := str(epithets[_h([d.seed_value, "re", _index(id), period]) % epithets.size()])
	var s := surname(d, id)
	return {"given": g, "surname": s, "epithet": e, "name": text("head", {"given": g, "surname": s, "epithet": e})}


## How much renown a rival house has: the generations it has lived plus a spread of its own, from the seed.
static func renown(d: GameDynasty, id: String) -> float:
	return float(d.gen) * float(setting("renown_per_gen")) + float(_h([d.seed_value, "rr", _index(id)]) % maxi(1, int(setting("renown_spread"))))


## The dynasty's own renown, from what it has reached.
static func house_renown(d: GameDynasty) -> float:
	var r: Dictionary = setting("renown_house")
	return float(d.achievements.size()) * float(r["milestone"]) + float(d.slain_bosses.size()) * float(r["legend"]) \
		+ float(GameHouseGoals.done_count(d)) * float(r["goal"])


static func is_ahead(d: GameDynasty, id: String) -> bool:
	return renown(d, id) > house_renown(d)


# ---------------------------------------------------------------- what they chase

static func _age_start(d: GameDynasty) -> int:
	return (d.age_number() - 1) * GameAges.age_length() + 1


## Towns and guilds are raced for in cycles of `claim_cycle` generations (an Age is far longer): the cycle the dynasty is in, and
## the generation it starts on.
static func cycle(d: GameDynasty) -> int:
	return int(floor(float(maxi(1, d.gen) - 1) / float(maxi(1, int(setting("claim_cycle"))))))


static func _cycle_start(d: GameDynasty) -> int:
	return cycle(d) * maxi(1, int(setting("claim_cycle"))) + 1


## The legends of the world: the creatures that are bosses.
static func legends() -> Array:
	return GameData.creatures.filter(func(c): return c.get("boss", false))


static func legend_name(id: String) -> String:
	for c in legends():
		if str(c["id"]) == id:
			return str(c["name"])
	return id


## The generation (this Age) in which the rival slays a legend, or -1 when it does not chase that one.
static func legend_claim(d: GameDynasty, id: String, legend_id: String) -> int:
	if focus(d, id) != "legends":
		return -1
	var age := d.age_number()
	if _h([d.seed_value, "rcl", _index(id), age, legend_id]) % 100 >= int(setting("chase_percent")):
		return -1
	var min_gen := 1
	for c in legends():
		if str(c["id"]) == legend_id:
			min_gen = int(c["min_gen"])
	var off := min_gen - 1 + _h([d.seed_value, "rcg", _index(id), age, legend_id]) % maxi(1, int(setting("legend_spread")))
	return _age_start(d) + clampi(off, 0, GameAges.age_length() - 1)


## The town a towns rival courts in this cycle, or "".
static func chosen_town(d: GameDynasty, id: String) -> String:
	if focus(d, id) != "towns":
		return ""
	var towns: Array = setting("towns")
	return str(towns[_h([d.seed_value, "rct", _index(id), cycle(d)]) % towns.size()])


## The generation (this cycle) in which the rival takes a town, or -1.
static func town_claim(d: GameDynasty, id: String, town: String) -> int:
	if chosen_town(d, id) != town:
		return -1
	return _cycle_start(d) + _h([d.seed_value, "rcw", _index(id), cycle(d), town]) % maxi(1, int(setting("claim_cycle")))


## The generation (this cycle) in which the rival founds its guild, or -1.
static func guild_claim(d: GameDynasty, id: String) -> int:
	if focus(d, id) != "guild":
		return -1
	if _h([d.seed_value, "rcd", _index(id), cycle(d)]) % 100 >= int(setting("chase_percent")):
		return -1
	return _cycle_start(d) + _h([d.seed_value, "rcy", _index(id), cycle(d)]) % maxi(1, int(setting("claim_cycle")))


## The earliest claim of any rival on a thing the house can race for: {rival, gen, taken (the claim is made by now), key} or {}.
## `kind` is legend, town or guild; `key` the legend's id or the town's (for a legend, "" means any legend that still walks this Age).
static func claim(d: GameDynasty, kind: String, key: String = "") -> Dictionary:
	var best := {}
	for id in ids():
		if GameMatches.is_kin_house(d, id):   # a house bound by a marriage sets the race aside (GameMatches; never without a tie)
			continue
		var keys: Array = [key]
		if kind == "legend" and key == "":
			keys = legends().filter(func(c): return GameQuests.roams(d, str(c["id"]))).map(func(c): return str(c["id"]))
		for k in keys:
			var g := -1
			match kind:
				"legend":
					g = legend_claim(d, id, str(k))
				"town":
					g = town_claim(d, id, str(k))
				"guild":
					g = guild_claim(d, id)
			if g < 0:
				continue
			if best.is_empty() or g < int(best["gen"]):
				best = {"rival": id, "gen": g, "taken": g <= d.gen, "key": str(k)}
	return best


## What a rival is up to, in short lines: legends it hunts or has slain, the town it courts, the guild it gathers.
static func doings(d: GameDynasty, id: String) -> Array:
	var out: Array = []
	match focus(d, id):
		"legends":
			for c in legends():
				var g := legend_claim(d, id, str(c["id"]))
				if g < 0:
					continue
				var slain := d.slain_bosses.has(str(c["id"]))
				if g <= d.gen and not slain:
					out.append(text("legend_taken", {"legend": str(c["name"])}))
				elif g > d.gen and GameQuests.roams(d, str(c["id"])):
					out.append(text("legend_chasing", {"legend": str(c["name"])}))
		"towns":
			var t := chosen_town(d, id)
			var nm := str(GameWorld.place(t).get("name", t))
			out.append(text("town_taken", {"town": nm}) if town_claim(d, id, t) <= d.gen else text("town_chasing", {"town": nm}))
		"guild":
			var g := guild_claim(d, id)
			if g >= 0:
				out.append(text("guild_taken") if g <= d.gen else text("guild_chasing"))
	return out


# ---------------------------------------------------------------- the record

static func met_count(d: GameDynasty, id: String) -> int:
	var m: Variant = d.rival_log.get("met", {})
	return int(m.get(id, 0)) if typeof(m) == TYPE_DICTIONARY else 0


static func beaten_notices(d: GameDynasty) -> int:
	return int(d.rival_log.get("beat", 0))


## A saved rival record made safe: counts and spans as whole numbers, for known rivals only.
static func load_log(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	GameData.load_all()
	for k in ["met", "seen"]:
		var src: Variant = v.get(k)
		if typeof(src) != TYPE_DICTIONARY:
			continue
		var m := {}
		for id in ids():
			var n: Variant = src.get(id)
			if typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) and float(n) >= 0.0:
				m[id] = int(n)
		if not m.is_empty():
			out[k] = m
	var b: Variant = v.get("beat")
	if typeof(b) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(b)) and float(b) > 0.0:
		out["beat"] = int(b)
	var feel := {}
	var whys := {}
	for id in ids():
		var n: Variant = GameLoad.dict(v.get("feel")).get(id)
		if not GameLoad.is_num(n) or int(clampf(float(n), -100.0, 100.0)) == 0:
			continue
		feel[id] = int(clampf(float(n), -100.0, 100.0))
		var w: Variant = GameLoad.dict(v.get("why")).get(id)
		if feel[id] < 0 and typeof(w) == TYPE_STRING and REASONS.has(w):
			whys[id] = w
	if not feel.is_empty():
		out["feel"] = feel
	if not whys.is_empty():
		out["why"] = whys
	var t := GameLoad.dict(v.get("threat"))
	if t.get("rival") is String and t["rival"] in ids() and GameLoad.is_num(t.get("year")) and absf(float(t["year"])) < 1.0e9:
		out["threat"] = {"rival": t["rival"], "year": int(t["year"])}
	if GameLoad.is_num(v.get("raided")) and absf(float(v["raided"])) < 1.0e9:
		out["raided"] = int(v["raided"])
	return out


# ---------------------------------------------------------------- how a house feels

## How rival house `id` feels about the family, -100 to 100 (0 indifferent): the feeling kept, envy while the family is the greater
## house, and the bond of a marriage still remembered.
static func relation(d: GameDynasty, id: String) -> int:
	var n := int((d.rival_log.get("feel", {}) as Dictionary).get(id, 0))
	if not is_ahead(d, id):
		n += int(setting("envy_feel"))
	if GameMatches.is_kin_house(d, id):
		n += int(setting("kin_feel"))
	return GameFamilyDrama.cap_feeling(d, id, clampi(n, -100, 100))   # (a feud lets no feeling rise)


static func relation_word(d: GameDynasty, id: String) -> String:
	var n := relation(d, id)
	if n <= int(setting("raid_below")):
		return text("feel_hostile")
	if n <= int(setting("raid_below")) / 2:
		return text("feel_strained")
	return text("feel_warm") if n >= int(setting("gift_top")) else text("feel_cool")


## Why the house bears the family ill will: the last hurt it holds, else envy.
static func reason(d: GameDynasty, id: String) -> String:
	var f := GameFamilyDrama.feud(d, id)
	if not f.is_empty():
		return GameFamilyDrama.text("feud_reason", {"name": f["name"]})
	return text("why_" + str((d.rival_log.get("why", {}) as Dictionary).get(id, "envy")))


## Moves the feeling kept by `by` (a hurt may name its reason, a key of REASONS). Returns [{t, k}] for an event's effects, [] for a house
## from before GameRaids.RULES_GEN, an unknown rival or no change.
static func shift(d: GameDynasty, id: String, by: int, why: String = "") -> Array:
	if by == 0 or not GameRaids.new_rules(d) or id not in ids():
		return []
	var feel: Dictionary = d.rival_log.get("feel", {})
	feel[id] = clampi(int(feel.get(id, 0)) + by, -100, 100)
	d.rival_log["feel"] = feel
	if by < 0 and REASONS.has(why):
		var whys: Dictionary = d.rival_log.get("why", {})
		whys[id] = why
		d.rival_log["why"] = whys
	_tidy(d, id)
	return [{"t": text("shift_better" if by > 0 else "shift_worse", {"house": house_name(d, id)}), "k": "good" if by > 0 else "bad"}]


## A feeling that has come to nothing is forgotten, with its reason.
static func _tidy(d: GameDynasty, id: String) -> void:
	var feel: Dictionary = d.rival_log.get("feel", {})
	if int(feel.get(id, 0)) == 0:
		feel.erase(id)
	for k in ["feel", "why"]:
		var part: Dictionary = d.rival_log.get(k, {})
		if int(feel.get(id, 0)) >= 0 and k == "why":
			part.erase(id)
		if part.is_empty():
			d.rival_log.erase(k)


## The years ease every feeling, `feel_ease` a year toward nothing. `year_end` is the world's year now (a parameter so a test can set it).
static func on_years(d: GameDynasty, years: float, year_end: float = -1.0) -> void:
	if years <= 0.0 or not d.rival_log.has("feel"):
		return
	var end := d.world.year if year_end < 0.0 else year_end
	var n := (int(floor(end)) - int(floor(end - years))) * int(setting("feel_ease"))
	for id in ids():
		if (d.rival_log.get("feel", {}) as Dictionary).has(id):
			d.rival_log["feel"][id] = int(move_toward(float(d.rival_log["feel"][id]), 0.0, float(n)))
			_tidy(d, id)


## The rival house that has set out against the family: {rival, year (the year it was told)}, or {}.
static func threat(d: GameDynasty) -> Dictionary:
	return d.rival_log.get("threat", {})


## The name of the house whose raid is the waiting event.
static func house_of_raid(d: GameDynasty) -> String:
	return str(d.pending_event.get("rival_house", text("some_house")))


static func gift_cost(d: GameDynasty) -> int:
	return int(round(float(setting("gift_gold")) * GameData.enemy_scale(d.gen)))


## Why a gift cannot be sent to rival house `id` now, "" when it can.
static func gift_error(d: GameDynasty, id: String) -> String:
	if d.heir == null or d.state != "life" or id not in ids() or not GameRaids.new_rules(d):
		return text("gift_no_one")
	if GameFamilyDrama.in_feud(d, id):
		return GameFamilyDrama.text("feud_gift", {"house": house_name(d, id)})
	if relation(d, id) >= int(setting("gift_top")):
		return text("gift_enough", {"house": house_name(d, id)})
	if d.heir.gold < gift_cost(d):
		return text("gift_poor", {"gold": GameText.num(gift_cost(d))})
	return ""


## Sends rival house `id` a gift of gold, which mends the feeling: {ok, text}. No dice.
static func give_gift(d: GameDynasty, id: String) -> Dictionary:
	var why := gift_error(d, id)
	if why != "":
		return {"ok": false, "text": why}
	var gold := gift_cost(d)
	d.heir.gold -= gold
	shift(d, id, int(setting("gift_feel")))
	var line := text("gift_sent", {"heir": d.heir.name, "house": house_name(d, id), "gold": GameText.num(gold)})
	d._say(line)
	return {"ok": true, "text": line}


# ---------------------------------------------------------------- notices

## The rival that is also after a board notice this generation, or "". A keyed hash of the seed, the rival, the notice and the generation.
static func quest_rival(d: GameDynasty, quest_id: String) -> String:
	for id in ids():
		if _h([d.seed_value, "rq", _index(id), quest_id, d.gen]) % 100 < int(setting("quest_percent")):
			return id
	return ""


static func quest_note(d: GameDynasty, quest_id: String) -> String:
	var r := quest_rival(d, quest_id)
	return text("quest_rival", {"house": house_name(d, r)}) if r != "" else ""


## Called by the board after a notice is turned in: when a rival was also after it, the house is paid `beat_gold` more (scaled by the
## generation) and the win is kept. Returns the line it said, or "". Only a screen calls this.
static func beat_quest(d: GameDynasty, quest_id: String) -> String:
	var r := quest_rival(d, quest_id)
	if r == "" or d.heir == null:
		return ""
	var gold := int(round(float(setting("beat_gold")) * GameData.enemy_scale(d.gen) * GameFamilyDrama.notice_mult(d, r)))
	d.heir.gold += gold
	d.rival_log["beat"] = beaten_notices(d) + 1
	shift(d, r, int(setting("notice_feel")), "notice")
	var line := text("quest_beat", {"heir": d.heir.name, "house": house_name(d, r), "gold": GameText.num(gold), "title": str(GameQuests.def(quest_id).get("name", quest_id))})
	d._say(line)
	return line


# ---------------------------------------------------------------- meetings

static func _towns() -> Array:
	return GameData.world["locations"].filter(func(l): return str(l.get("type", "")) == "town").map(func(l): return str(l["id"]))


## The rival met in a town on a day, or {}: {rival, house, head, place, stance, line, span}. A pure function of the seed, the rival,
## the town and the day (a rival keeps to one town for `meet_span_days`). Nothing is recorded: see `meet`.
static func meeting(d: GameDynasty, place: String, day: int) -> Dictionary:
	var towns := _towns()
	if towns.is_empty() or place not in towns:
		return {}
	var span := int(floor(float(day) / float(maxi(1, int(setting("meet_span_days"))))))
	for id in ids():
		if str(towns[_h([d.seed_value, "rl", _index(id), span]) % towns.size()]) != place:
			continue
		if _h([d.seed_value, "rm", _index(id), span]) % 100 >= int(setting("meet_percent")):
			continue
		var h := head(d, id)
		var stance := "ahead" if is_ahead(d, id) else "behind"
		var lines: Array = data()["stance_lines"][stance]
		var line := str(lines[_h([d.seed_value, "rv", _index(id), span]) % lines.size()]).format({"head": h["name"], "surname": h["surname"], "heir": d.heir.name if d.heir != null else ""})
		return {"rival": id, "house": house_name(d, id), "head": h["name"], "place": place, "stance": stance, "line": line, "span": span}
	return {}


## `meeting`, once per rival and span: the meeting is kept in the record, the first one ever brings a letter, and the line is returned
## (or {} when nobody is met or the same meeting was already had). Only the open world's greeting calls this.
static func meet(d: GameDynasty, place: String, day: int) -> Dictionary:
	if d.heir == null or d.state != "life":
		return {}
	var m := meeting(d, place, day)
	if m.is_empty():
		return {}
	var id := str(m["rival"])
	var seen: Dictionary = d.rival_log.get("seen", {})
	if seen.has(id) and int(seen[id]) == int(m["span"]):
		return {}
	var first: bool = d.rival_log.get("met", {}).is_empty()
	seen[id] = int(m["span"])
	var met: Dictionary = d.rival_log.get("met", {})
	met[id] = int(met.get(id, 0)) + 1
	d.rival_log["seen"] = seen
	d.rival_log["met"] = met
	d._say(str(m["line"]))
	if first:
		GameLetters.deliver(d, "rival", "first", str(m["house"]))
	return m


# ---------------------------------------------------------------- checks

static func validate() -> Array:
	var bad: Array = []
	var s: Variant = data().get("settings")
	if typeof(s) != TYPE_DICTIONARY:
		return ["rivals: no settings"]
	for k in ["count", "chase_percent", "legend_spread", "claim_cycle", "quest_percent", "meet_percent", "meet_span_days", "first_mult", "contested_mult", "beat_gold", "heads_change", "renown_per_gen", "renown_spread"]:
		if typeof(s.get(k)) not in [TYPE_INT, TYPE_FLOAT] or float(s[k]) < 0.0:
			bad.append("rivals: setting '%s' must be a number of 0 or more" % k)
	if typeof(s.get("count")) in [TYPE_INT, TYPE_FLOAT] and (int(s["count"]) < 1 or int(s["count"]) > 5):
		bad.append("rivals: count must be 1 to 5")
	for k in ["feel_ease", "envy_feel", "kin_feel", "notice_feel", "goal_feel", "raid_below", "raid_yearly", "raid_rest_years", "raid_held_feel", "raid_taken_feel", "gift_gold", "gift_feel", "gift_top"]:
		if not GameLoad.is_num(s.get(k)):
			return bad + ["rivals: setting '%s' must be a number" % k]
	if float(s["raid_below"]) >= 0.0 or float(s["raid_below"]) < -100.0:
		bad.append("rivals: raid_below must be from -100 to under 0")
	if float(s["envy_feel"]) <= float(s["raid_below"]):
		bad.append("rivals: envy alone must not bring a raid (envy_feel above raid_below)")
	if float(s["raid_yearly"]) < 0.0 or float(s["raid_yearly"]) > 0.5 or float(s["raid_rest_years"]) < 1.0:
		bad.append("rivals: raid_yearly is a chance up to 0.5 and raid_rest_years 1 or more")
	if float(s["notice_feel"]) > 0.0 or float(s["goal_feel"]) > 0.0 or float(s["gift_feel"]) < 1.0 or float(s["gift_gold"]) < 1.0 or float(s["feel_ease"]) < 0.0:
		bad.append("rivals: a notice and a goal lost sour a house, a gift costs gold and mends, and the years ease")
	for k in ["chase_percent", "quest_percent", "meet_percent"]:
		if typeof(s.get(k)) in [TYPE_INT, TYPE_FLOAT] and float(s[k]) > 100.0:
			bad.append("rivals: '%s' is a percent (0 to 100)" % k)
	for k in ["meet_span_days", "heads_change", "legend_spread", "claim_cycle", "renown_spread"]:
		if typeof(s.get(k)) in [TYPE_INT, TYPE_FLOAT] and float(s[k]) < 1.0:
			bad.append("rivals: '%s' must be at least 1" % k)
	if typeof(s.get("first_mult")) in [TYPE_INT, TYPE_FLOAT] and typeof(s.get("contested_mult")) in [TYPE_INT, TYPE_FLOAT] and float(s["first_mult"]) < float(s["contested_mult"]):
		bad.append("rivals: first_mult must not be below contested_mult")
	var foci: Variant = s.get("foci")
	if typeof(foci) != TYPE_ARRAY or (foci as Array).is_empty():
		bad.append("rivals: foci must be a list")
	else:
		for f in foci:
			if str(f) not in FOCI:
				bad.append("rivals: '%s' is not a focus (%s)" % [f, ", ".join(FOCI)])
	var towns: Variant = s.get("towns")
	if typeof(towns) != TYPE_ARRAY or (towns as Array).is_empty():
		bad.append("rivals: towns must be a list")
	else:
		for t in towns:
			if GameWorld.place(str(t)).is_empty():
				bad.append("rivals: '%s' is not a place" % t)
	var rh: Variant = s.get("renown_house")
	if typeof(rh) != TYPE_DICTIONARY:
		bad.append("rivals: renown_house is missing")
	else:
		for k in ["milestone", "legend", "goal"]:
			if typeof(rh.get(k)) not in [TYPE_INT, TYPE_FLOAT]:
				bad.append("rivals: renown_house.%s must be a number" % k)
	for k in ["house", "head", "focus_legends", "focus_towns", "focus_guild", "ahead", "behind", "met", "none_met", "legend_taken", "legend_chasing",
			"town_taken", "town_chasing", "guild_taken", "guild_chasing", "quest_rival", "quest_beat", "quest_count", "no_rivals",
			"feel_hostile", "feel_strained", "feel_cool", "feel_warm", "feel_line", "why_envy", "why_notice", "why_goal", "why_blood", "shift_better", "shift_worse", "some_house",
			"threat_line", "gift_button", "gift_sent", "gift_enough", "gift_poor", "gift_no_one"]:
		if str(data().get("text", {}).get(k, "")) == "":
			bad.append("rivals: the text '%s' is missing" % k)
	for stance in ["ahead", "behind"]:
		var lines: Variant = data().get("stance_lines", {}).get(stance)
		if typeof(lines) != TYPE_ARRAY or (lines as Array).is_empty():
			bad.append("rivals: stance_lines.%s needs at least one line" % stance)
	if GameData.names.get("surnames", []).size() < int(s.get("count", 0)) + 1:
		bad.append("rivals: not enough surnames for the rival houses")
	return bad
