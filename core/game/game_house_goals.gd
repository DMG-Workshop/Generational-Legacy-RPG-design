## Dynasty goals (roadmap item 28; data/dynasty/goals.json). The house picks one goal at a time (rule a town, slay legends, found a guild)
## and chases it across heirs. A goal's progress is read from what the dynasty already counts (a faction's standing, GameAchievements'
## counts), never kept as a second tally, except the baseline taken when the goal was picked (so "slay a legend" means one MORE than
## the house had slain). Stages pay a reward once each on the way; the last stage finishes the goal and is paid more when the house
## beats a rival house to it and less when a rival got there first (GameRivals, no dice). Reaching a stage is asked for by the screens
## (GameTitles.announce), never by the rules of a life, so the autopilot picks no goal, reaches no stage and no fight changes.
## `GameDynasty.house_goals` is {active: {id, gen, base, base_legends, claimed}, done: {id: {gen, year, heir, mult}}}, saved only once
## something is in it.
class_name GameHouseGoals
extends RefCounted

const PATH := "res://data/dynasty/goals.json"
const NEED_KINDS := ["faction", "count"]
const OWN := ["holdings", "crown"]   # counts of the kingdom, asked for here only: the towns held, and 1 while a crown is worn
const CONTESTS := ["legend", "town", "guild"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func defs() -> Array:
	return data().get("goals", [])


static func def(id: String) -> Dictionary:
	for g in defs():
		if str(g["id"]) == id:
			return g
	return {}


static func name_of(id: String) -> String:
	return str(def(id).get("name", id))


# ---------------------------------------------------------------- state

static func active(d: GameDynasty) -> Dictionary:
	var a: Variant = d.house_goals.get("active", {})
	return a if typeof(a) == TYPE_DICTIONARY else {}


static func active_id(d: GameDynasty) -> String:
	return str(active(d).get("id", ""))


static func done(d: GameDynasty) -> Dictionary:
	var a: Variant = d.house_goals.get("done", {})
	return a if typeof(a) == TYPE_DICTIONARY else {}


static func done_count(d: GameDynasty) -> int:
	return done(d).size()


## The goals the house may still pick: not reached yet.
static func pickable(d: GameDynasty) -> Array:
	return defs().filter(func(g): return not done(d).has(str(g["id"])))


static func pick(d: GameDynasty, id: String) -> Dictionary:
	if d.heir == null or d.state != "life":
		return {"ok": false, "text": text("not_alive")}
	var g := def(id)
	if g.is_empty():
		return {"ok": false, "text": text("unknown")}
	if done(d).has(id):
		return {"ok": false, "text": text("already_done")}
	if active_id(d) != "":
		return {"ok": false, "text": text("has_goal")}
	var base := {}
	for n in g["needs"]:
		if str(n["what"]) == "count":
			base[str(n["count"])] = count(d, str(n["count"]))
	d.house_goals["active"] = {"id": id, "gen": d.gen, "base": base, "base_legends": d.slain_bosses.keys(), "claimed": []}
	var line := text("picked", {"heir": d.heir.name, "name": str(g["name"])})
	d._say(line)
	return {"ok": true, "text": line}


## Gives up the goal being chased. Rewards already paid stay paid; the progress made does not carry to a later try.
static func drop(d: GameDynasty) -> Dictionary:
	var id := active_id(d)
	if id == "":
		return {"ok": false, "text": text("no_goal")}
	d.house_goals.erase("active")
	var line := text("dropped", {"name": name_of(id)})
	d._say(line)
	return {"ok": true, "text": line}


# ---------------------------------------------------------------- progress

## One count about the dynasty: the milestones' (GameAchievements), or one of the kingdom's.
static func count(d: GameDynasty, key: String) -> float:
	match key:
		"holdings":
			return float(GameKingdom.holdings(d).size())
		"crown":
			return 1.0 if GameCrown.crowned(d) else 0.0
	return GameAchievements.count(d, key)


## How far one need is: {share (0 to 1), text}.
static func need_progress(d: GameDynasty, a: Dictionary, n: Dictionary) -> Dictionary:
	if str(n["what"]) == "faction":
		var fid := str(n["faction"])
		var rank := {}
		for r in GameFactions.data()["ranks"]:
			if str(r["id"]) == str(n["rank"]):
				rank = r
		var goal := maxi(1, int(rank.get("min", 1)))
		var have := GameFactions.standing(d, fid)
		return {"share": clampf(float(have) / float(goal), 0.0, 1.0),
			"text": text("need_faction", {"faction": GameFactions.name_of(fid),"rank": str(rank.get("name", n["rank"])), "have": GameText.num(maxi(0, have)), "goal": GameText.num(goal)})}
	var key := str(n["count"])
	var base := 0.0
	if bool(n.get("since", false)):
		var b: Variant = a.get("base", {}).get(key, 0.0)
		base = float(b) if typeof(b) in [TYPE_INT, TYPE_FLOAT] else 0.0
	var goal_n := float(n["goal"])
	var got := clampf(count(d, key) - base, 0.0, goal_n)
	return {"share": clampf(got / goal_n, 0.0, 1.0),
		"text": text("need_count", {"label": str(data()["labels"].get(key, key)), "have": GameText.num(int(got)), "goal": GameText.num(int(goal_n))})}


## The goal being chased, worked out now: {id, share, needs: [{share, text}], claimed} or {} for none.
static func progress(d: GameDynasty) -> Dictionary:
	var a := active(d)
	var g := def(str(a.get("id", "")))
	if g.is_empty():
		return {}
	var needs: Array = []
	var total := 0.0
	for n in g["needs"]:
		var p := need_progress(d, a, n)
		needs.append(p)
		total += float(p["share"])
	var share := total / float(maxi(1, needs.size()))
	if needs.all(func(p): return float(p["share"]) >= 1.0):
		share = 1.0
	return {"id": str(g["id"]), "share": share, "needs": needs, "claimed": a.get("claimed", [])}


# ---------------------------------------------------------------- rewards and rivals

static func gift_text(r: Dictionary) -> String:
	var parts: Array = []
	for k in ["gold", "potions", "xp"]:
		if int(r.get(k, 0)) > 0:
			parts.append(text("gift_" + k, {k: GameText.num(int(r[k]))}))
	return ", ".join(parts) if not parts.is_empty() else text("gift_none")


## What a reward is worth to this heir now, scaled as prices and levels are, times `mult`: {gold, potions, xp}.
static func worth(d: GameDynasty, r: Dictionary, mult: float = 1.0) -> Dictionary:
	return {"gold": int(round(float(r.get("gold", 0)) * GameData.enemy_scale(d.gen) * mult)),
		"potions": int(round(float(r.get("potions", 0)) * mult)),
		"xp": int(round(float(r.get("xp", 0)) * float(maxi(1, d.heir.level)) * mult))}


static func _pay(d: GameDynasty, w: Dictionary) -> void:
	d.heir.gold += int(w["gold"])
	d.heir.potions += int(w["potions"])
	if int(w["xp"]) > 0:
		d.heir.gain_xp(int(w["xp"]))


## The legend a legend goal was met by: the first one slain since the goal was picked (the soonest slain, then by id), or "".
static func new_legend(d: GameDynasty, a: Dictionary) -> String:
	var had: Array = a.get("base_legends", [])
	var best := ""
	for id in d.slain_bosses:
		if str(id) in had:
			continue
		if best == "" or int(d.slain_bosses[id]) < int(d.slain_bosses[best]) or (int(d.slain_bosses[id]) == int(d.slain_bosses[best]) and str(id) < best):
			best = str(id)
	return best


## The race against the rivals for a goal: {state: none | chased | taken, rival, house, mult, text}. `key` is the legend that finished it
## (omit it while the goal is still being chased: any legend that still walks counts).
static func contest(d: GameDynasty, g: Dictionary, key: String = "") -> Dictionary:
	var c: Dictionary = g.get("contest", {})
	var out := {"state": "none", "rival": "", "house": "", "mult": 1.0, "text": text("contest_none")}
	if c.is_empty():
		return out
	var kind := str(c.get("kind", ""))
	var k := key if kind == "legend" else str(c.get("town", ""))
	var cl := GameRivals.claim(d, kind, k)
	if cl.is_empty():
		return out
	out["rival"] = str(cl["rival"])
	out["house"] = GameRivals.house_name(d, str(cl["rival"]))
	if bool(cl["taken"]):
		out["state"] = "taken"
		out["mult"] = float(GameRivals.setting("contested_mult"))
		out["text"] = text("contest_taken", {"house": out["house"]})
	else:
		out["state"] = "chased"
		out["mult"] = float(GameRivals.setting("first_mult"))
		out["text"] = text("contest_chased", {"house": out["house"]})
	return out


# ---------------------------------------------------------------- reaching

## Pays every stage the house has reached and not yet been paid for, finishing the goal at the last. Returns the lines told. A living heir
## only. Draws no die. The screens call this (GameTitles.announce); the rules of a life never do.
static func announce(d: GameDynasty) -> Array:
	var told: Array = []
	if d == null or d.heir == null or d.state != "life":
		return told
	var a := active(d)
	var g := def(str(a.get("id", "")))
	if g.is_empty():
		return told
	var share := float(progress(d).get("share", 0.0))
	var stages: Array = g["stages"]
	var claimed: Array = a["claimed"]
	for i in stages.size():
		if i in claimed or share + 0.0001 < float(stages[i]["at"]):
			continue
		claimed.append(i)
		var last := i == stages.size() - 1
		if not last:
			var w := worth(d, stages[i]["reward"])
			_pay(d, w)
			var line := text("stage", {"name": str(g["name"]), "gift": gift_text(w)})
			d._say(line)
			told.append(line)
			var letter := GameLetters.deliver(d, "stage", "%s:%d" % [g["id"], i], str(g["name"]))
			if not letter.is_empty():
				told.append(str(letter["text"]))
			continue
		var c := contest(d, g, new_legend(d, a))
		var wl := worth(d, stages[i]["reward"], float(c["mult"]))
		_pay(d, wl)
		var extra := ""
		if str(c["state"]) == "chased":
			GameRivals.shift(d, str(c["rival"]), int(GameRivals.setting("goal_feel")), "goal")   # beaten to it: they will not forget soon
			extra = " (%s)" % text("bonus", {"house": c["house"], "mult": str(c["mult"])})
		elif str(c["state"]) == "taken":
			extra = " (%s)" % text("shared", {"house": c["house"], "mult": str(c["mult"])})
		var done_line := text("done", {"name": str(g["name"]), "gift": gift_text(wl) + extra})
		d._say(done_line)
		told.append(done_line)
		d.house_goals["done"] = done(d)
		d.house_goals["done"][str(g["id"])] = {"gen": d.gen, "year": int(floor(d.world.year)), "heir": d.heir.name, "mult": float(c["mult"])}
		d.house_goals.erase("active")
		var fin := GameLetters.deliver(d, "goal", str(g["id"]), str(g["name"]))
		if not fin.is_empty():
			told.append(str(fin["text"]))
		break
	return told


## What a screen says of a goal that is done: who finished it and when.
static func done_line(d: GameDynasty, id: String) -> String:
	var got: Dictionary = done(d).get(id, {})
	if got.is_empty():
		return ""
	return text("done_line", {"heir": str(got.get("heir", "")), "gen": GameText.num(int(got.get("gen", 1))), "year": GameText.num(int(got.get("year", 0)))})


# ---------------------------------------------------------------- saving

## A saved goal record made safe: a known active goal with whole-number baselines, known stages paid, and the goals done.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var fin := {}
	var dn: Variant = v.get("done")
	if typeof(dn) == TYPE_DICTIONARY:
		for g in defs():
			var id := str(g["id"])
			var got: Variant = dn.get(id)
			if typeof(got) != TYPE_DICTIONARY:
				continue
			fin[id] = {"gen": maxi(1, _int(got.get("gen"), 1)), "year": maxi(0, _int(got.get("year"), 0)),
				"heir": str(got["heir"]) if typeof(got.get("heir")) == TYPE_STRING else "",
				"mult": float(got["mult"]) if typeof(got.get("mult")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(got["mult"])) else 1.0}
	if not fin.is_empty():
		out["done"] = fin
	var a: Variant = v.get("active")
	if typeof(a) == TYPE_DICTIONARY and typeof(a.get("id")) == TYPE_STRING and not def(str(a["id"])).is_empty() and not fin.has(str(a["id"])):
		var g := def(str(a["id"]))
		var base := {}
		if typeof(a.get("base")) == TYPE_DICTIONARY:
			for k in a["base"]:
				var n: Variant = a["base"][k]
				if str(k) in GameAchievements.COUNTS + OWN and typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)):
					base[str(k)] = float(n)
		var legends: Array = []
		if typeof(a.get("base_legends")) == TYPE_ARRAY:
			for l in a["base_legends"]:
				if typeof(l) == TYPE_STRING:
					legends.append(l)
		var claimed: Array = []
		if typeof(a.get("claimed")) == TYPE_ARRAY:
			for c in a["claimed"]:
				if typeof(c) in [TYPE_INT, TYPE_FLOAT] and int(c) == c and int(c) >= 0 and int(c) < (g["stages"] as Array).size() - 1 and int(c) not in claimed:
					claimed.append(int(c))
		out["active"] = {"id": str(a["id"]), "gen": maxi(1, _int(a.get("gen"), 1)), "base": base, "base_legends": legends, "claimed": claimed}
	return out


static func _int(v: Variant, fallback: int) -> int:
	return int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) else fallback


# ---------------------------------------------------------------- checks

static func validate() -> Array:
	var bad: Array = []
	var list: Array = defs()
	if list.is_empty():
		return ["goals: the list is empty or unreadable"]
	for k in ["picked", "dropped", "stage", "done", "no_goal", "has_goal", "unknown", "already_done", "not_alive", "gift_gold", "gift_potions", "gift_xp",
			"gift_none", "need_faction", "need_count", "contest_none", "contest_chased", "contest_taken", "bonus", "shared", "done_line"]:
		if str(data().get("text", {}).get(k, "")) == "":
			bad.append("goals: the text '%s' is missing" % k)
	var seen := {}
	var ranks: Array = GameFactions.data()["ranks"].map(func(r): return str(r["id"]))
	for g in list:
		if typeof(g) != TYPE_DICTIONARY:
			bad.append("goals: an entry is not a dictionary")
			continue
		var id := str(g.get("id", ""))
		if id == "" or seen.has(id):
			bad.append("goals: '%s' is missing an id or is listed twice" % id)
		seen[id] = true
		for k in ["name", "about"]:
			if str(g.get(k, "")).strip_edges() == "":
				bad.append("goal %s: needs %s" % [id, k])
		var needs: Variant = g.get("needs")
		if typeof(needs) != TYPE_ARRAY or (needs as Array).is_empty():
			bad.append("goal %s: needs at least one need" % id)
		else:
			for n in needs:
				if typeof(n) != TYPE_DICTIONARY or str(n.get("what", "")) not in NEED_KINDS:
					bad.append("goal %s: a need is not one of %s" % [id, ", ".join(NEED_KINDS)])
				elif str(n["what"]) == "faction":
					if not GameFactions.has(n.get("faction")):
						bad.append("goal %s: '%s' is not a faction" % [id, n.get("faction", "")])
					if str(n.get("rank", "")) not in ranks:
						bad.append("goal %s: '%s' is not a rank" % [id, n.get("rank", "")])
					elif int(GameFactions.data()["ranks"][ranks.find(str(n["rank"]))]["min"]) <= 0:
						bad.append("goal %s: the rank '%s' is not one a house climbs to" % [id, n["rank"]])
				else:
					if str(n.get("count", "")) not in GameAchievements.COUNTS + OWN:
						bad.append("goal %s: '%s' is not something the house counts" % [id, n.get("count", "")])
					if typeof(n.get("goal")) not in [TYPE_INT, TYPE_FLOAT] or float(n["goal"]) <= 0.0:
						bad.append("goal %s: a count need needs a goal above 0" % id)
					if typeof(n.get("since")) != TYPE_BOOL:
						bad.append("goal %s: a count need says whether it counts `since` the goal was picked" % id)
					elif str(n.get("count", "")) not in data().get("labels", {}):
						bad.append("goal %s: the count '%s' has no label" % [id, n.get("count", "")])
		var stages: Variant = g.get("stages")
		if typeof(stages) != TYPE_ARRAY or (stages as Array).is_empty():
			bad.append("goal %s: needs stages" % id)
		else:
			var prev := 0.0
			for s in stages:
				var at: Variant = s.get("at") if typeof(s) == TYPE_DICTIONARY else null
				if typeof(at) not in [TYPE_INT, TYPE_FLOAT] or float(at) <= prev or float(at) > 1.0:
					bad.append("goal %s: stages must rise above 0 and end at 1.0" % id)
					break
				prev = float(at)
				var r: Variant = s.get("reward")
				if typeof(r) != TYPE_DICTIONARY or int(r.get("gold", 0)) + int(r.get("potions", 0)) + int(r.get("xp", 0)) <= 0:
					bad.append("goal %s: a stage pays nothing" % id)
			if prev != 1.0:
				bad.append("goal %s: the last stage must be at 1.0" % id)
		var c: Variant = g.get("contest")
		if typeof(c) == TYPE_DICTIONARY:
			if str(c.get("kind", "")) not in CONTESTS:
				bad.append("goal %s: contest kind must be one of %s" % [id, ", ".join(CONTESTS)])
			elif str(c["kind"]) == "town" and str(c.get("town", "")) not in GameRivals.setting("towns"):
				bad.append("goal %s: the town '%s' is not one the rivals court" % [id, c.get("town", "")])
		elif c != null:
			bad.append("goal %s: contest must be a dictionary" % id)
	return bad
