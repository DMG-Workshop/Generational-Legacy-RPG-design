## Heirs passed over (roadmap item 27). When the player chooses an heir on the succession screen, the children not chosen
## may hold it against the house: each is kept in `GameDynasty.rivals` with a grudge, stronger the more they outshone the
## one chosen. For `rival_gens` generations a rival may make trouble as the years pass: take gold, spoil a potion or
## waylay the heir. A grudge is let go by making peace for gold (the hall's Grudges list).
##
## It reaches the game only through `note_passed_over`, which the succession screen calls, so the autopilot and the
## tests, which choose an heir with GameDynasty.choose_heir alone, never have a rival and never meet one. Every roll is
## on dice keyed on the dynasty seed, the rival and the year (never the dynasty's own), and a house with no rival
## returns before any of it. The rivals are saved only once there is one. Data and text: data/game/family_hall.json.
class_name GameRivals
extends RefCounted


## Whether a candidate is a child of the house, not an adopted companion or a distant cousin: only a child can resent being passed over.
static func is_child(c: GameHeir) -> bool:
	if c.companion_id != "":
		return false
	return c.parent_names.is_empty() or not str(c.parent_names[0]).begins_with("(")


## The yearly chance a rival makes trouble, from how far they outshone `rival_to_beat` (a GameHall.score): `grudge_base` at
## least, more for each point of gap, never above `grudge_max`.
static func grudge_for(c: GameHeir, rival_to_beat: float) -> float:
	var gap := maxf(0.0, GameHall.score(c) - rival_to_beat)
	return clampf(GameHall.setting("grudge_base") + GameHall.setting("grudge_gap_scale") * gap, 0.0, GameHall.setting("grudge_max"))


static func risk_text(c: GameHeir, best_other_score: float) -> String:
	var g := grudge_for(c, best_other_score)
	var top := GameHall.setting("grudge_max")
	if g < GameHall.setting("grudge_base") + (top - GameHall.setting("grudge_base")) * 0.34:
		return GameHall.text("risk_low")
	if g < GameHall.setting("grudge_base") + (top - GameHall.setting("grudge_base")) * 0.67:
		return GameHall.text("risk_mid")
	return GameHall.text("risk_high")


## The player has chosen candidate `chosen`: every other child of the house is passed over and kept as a rival (at most `rival_max`,
## the most aggrieved first, and the ones from generations past `rival_gens` ago are let go). Call before GameDynasty.choose_heir.
static func note_passed_over(d: GameDynasty, chosen: int) -> Array:
	var out: Array = []
	if d.state != "succession" or chosen < 0 or chosen >= d.candidates.size():
		return out
	var kept := GameHall.score(d.candidates[chosen])
	var fresh: Array = []
	for i in d.candidates.size():
		var c: GameHeir = d.candidates[i]
		if i == chosen or not is_child(c):
			continue
		fresh.append({"name": c.full_name(), "race_id": c.race_id, "class_id": c.class_id, "gen": d.gen + 1, "grudge": snappedf(grudge_for(c, kept), 0.001)})
	var all: Array = active(d, d.gen + 1)
	all.append_array(fresh)
	all.sort_custom(func(a, b): return float(a["grudge"]) > float(b["grudge"]))
	d.rivals = all.slice(0, int(GameHall.setting("rival_max")))
	for r in fresh:
		if d.rivals.has(r):
			out.append(GameHall.text("passed_over", {"name": r["name"]}))
	for line in out:
		d._say(line)
	return out


## The rivals whose grudge is still held at generation `gen`: those passed over fewer than `rival_gens` generations ago.
static func active(d: GameDynasty, gen: int = -1) -> Array:
	var now := d.gen if gen < 0 else gen
	var out: Array = []
	for r in d.rivals:
		if now - int(r["gen"]) < int(GameHall.setting("rival_gens")):
			out.append(r)
	return out


## Time passes: for each whole year the world clock crossed, each rival who still holds a grudge may make trouble (once a year
## each, and at most `trouble_cap_per_call` in one call). `year_end` is the world's year now (a parameter so a test can set it).
## Returns at once with no dice for a house with no rival.
static func on_years(d: GameDynasty, years: float, msgs: Array, year_end: float = -1.0) -> void:
	if d.rivals.is_empty() or years <= 0.0 or d.state != "life" or d.heir == null:
		return
	var end := d.world.year if year_end < 0.0 else year_end
	var done := 0
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		for r in active(d):
			if done >= int(GameHall.setting("trouble_cap_per_call")):
				return
			var dice := RandomNumberGenerator.new()
			dice.seed = hash([d.seed_value, "rival", str(r["name"]), y])
			if dice.randf() >= float(r["grudge"]):
				continue
			var line := _trouble(d, r, dice)
			if line != "":
				msgs.append(line)
				d._say(line)
				done += 1


## One piece of trouble from `r`, picked by weight from what the heir has to lose; "" when there is nothing to take.
static func _trouble(d: GameDynasty, r: Dictionary, dice: RandomNumberGenerator) -> String:
	var kinds: Array = []
	var total := 0.0
	for k in GameHall.data()["trouble"]:
		if _can_take(d, k):
			kinds.append(k)
			total += float(k["weight"])
	if kinds.is_empty():
		return ""
	var roll := dice.randf() * total
	var pick: Dictionary = kinds[kinds.size() - 1]
	for k in kinds:
		roll -= float(k["weight"])
		if roll < 0.0:
			pick = k
			break
	var h := d.heir
	var n := 0
	match str(pick["takes"]):
		"gold":
			n = mini(h.gold, maxi(int(pick["min"]), int(float(h.gold) * float(pick["share"]))))
			h.gold -= n
		"potion":
			n = 1
			h.potions -= 1
		"hp":
			n = mini(h.hp - 1, maxi(int(pick["min"]), int(float(h.max_hp()) * float(pick["share"]))))
			h.hp -= n
	return GameHall.text("trouble_" + str(pick["id"]), {"name": r["name"], "n": GameText.num(n), "heir": h.name})


static func _can_take(d: GameDynasty, k: Dictionary) -> bool:
	match str(k["takes"]):
		"gold":
			return d.heir.gold > 0
		"potion":
			return d.heir.potions > 0
		"hp":
			return d.heir.hp > 1
	return false


## What making peace with rival `i` costs now: a share of the heir's gold, at least `peace_cost_min`.
static func peace_cost(d: GameDynasty) -> int:
	return maxi(int(GameHall.setting("peace_cost_min")), int(float(d.heir.gold) * GameHall.setting("peace_cost_share")))


## Why peace cannot be made with rival `i` now, "" when it can.
static func peace_error(d: GameDynasty, i: int) -> String:
	if i < 0 or i >= d.rivals.size():
		return GameHall.text("peace_none")
	if d.heir.gold < peace_cost(d):
		return GameHall.text("peace_cannot", {"gold": GameText.num(peace_cost(d))})
	return ""


## Pays to let a grudge go. Returns {ok, message}.
static func make_peace(d: GameDynasty, i: int) -> Dictionary:
	var why := peace_error(d, i)
	if why != "":
		return {"ok": false, "message": why}
	var name := str(d.rivals[i]["name"])
	d.heir.gold -= peace_cost(d)
	d.rivals.remove_at(i)
	var line := GameHall.text("peace_made", {"heir": d.heir.name, "name": name})
	d._say(line)
	return {"ok": true, "message": line}


## The saved rivals made safe: only well-formed entries, at most `rival_max`, a grudge within 0 to grudge_max.
static func load_list(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for r in v:
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("name")) != TYPE_STRING:
			continue
		var g: Variant = r.get("grudge", 0.0)
		var gen: Variant = r.get("gen", 1)
		if typeof(g) not in [TYPE_INT, TYPE_FLOAT] or typeof(gen) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(g)) or not is_finite(float(gen)):
			continue
		out.append({"name": str(r["name"]), "race_id": str(r.get("race_id", "human")), "class_id": str(r.get("class_id", "warrior")),
			"gen": maxi(1, int(gen)), "grudge": clampf(float(g), 0.0, GameHall.setting("grudge_max"))})
		if out.size() >= int(GameHall.setting("rival_max")):
			break
	return out
## Rival families (roadmap item 30; data/dynasty/rivals.json). Other houses share the world with the dynasty and race it for legends,
## towns and a guild, take board notices, and meet the heir in the towns. Everything about a rival (name, head, focus, what it chases in
## an Age, when it claims it, where it stands on a day) is a pure function of the dynasty's seed, the generation and the day, worked out
## with keyed hashes. A rival never draws a die from the dynasty's own dice, so no fight, hunt or save changes with rivals about; only the
## screens ask (the goals panel, the board and the open world's greeting), so the autopilot and the golden scenarios meet none.
## The one saved piece is `GameDynasty.rival_log` ({met: {rival: n}, seen: {rival: span}, beat: n}), saved only once something is in it.
class_name GameRivals
extends RefCounted

const PATH := "res://data/dynasty/rivals.json"
const FOCI := ["legends", "towns", "guild"]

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
	return out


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
	var gold := int(round(float(setting("beat_gold")) * GameData.enemy_scale(d.gen)))
	d.heir.gold += gold
	d.rival_log["beat"] = beaten_notices(d) + 1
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
			"town_taken", "town_chasing", "guild_taken", "guild_chasing", "quest_rival", "quest_beat", "quest_count", "no_rivals"]:
		if str(data().get("text", {}).get(k, "")) == "":
			bad.append("rivals: the text '%s' is missing" % k)
	for stance in ["ahead", "behind"]:
		var lines: Variant = data().get("stance_lines", {}).get(stance)
		if typeof(lines) != TYPE_ARRAY or (lines as Array).is_empty():
			bad.append("rivals: stance_lines.%s needs at least one line" % stance)
	if GameData.names.get("surnames", []).size() < int(s.get("count", 0)) + 1:
		bad.append("rivals: not enough surnames for the rival houses")
	return bad
