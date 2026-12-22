## A life's own course (roadmap items 81-87; data/dynasty/life.json):
##   - lasting injuries (81) and strain (82), asked for by the battle screen after a fight (`after_battle`), never by the rules of a
##     life; an injury lowers a stat (GameHeir.stat asks `stat_mult`), strain past its marks weakens every stat; a temple treats and
##     counsels, and strain eases with the years;
##   - an ambition (83) the heir may take up, fulfilled for gold and a legacy echo;
##   - a hobby (84) practised a year at a time for a little gold, the odd potion and less strain;
##   - mentoring (85): an heir past the middle of life spends a year teaching a child, who trains harder;
##   - stepping down (86): the heir hands the house on and stays as an advisor whose counsel is XP a year;
##   - last words (87): the death panel's choice, a will, a blessing or words the house remembers.
## A heir's own state is `GameHeir.life` (injuries, strain, ambition, hobby, mentored), the house's is `GameDynasty.saga` (advisor,
## last words); both are saved only when set. Every roll is on dice keyed on the seed.
class_name GameLife
extends RefCounted

const PATH := "res://data/dynasty/life.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _find(list_key: String, id: String) -> Dictionary:
	for e in data()[list_key]:
		if str(e["id"]) == id:
			return e
	return {}


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "life"] + parts)
	return r


# ---------------------------------------------------------------- stats (GameHeir.stat asks)

## What a heir's injuries and strain do to stat `s`: exactly 1.0 with none.
static func stat_mult(h: GameHeir, s: String) -> float:
	var m := 1.0
	for id in h.life.get("injuries", []):
		m *= 1.0 + float(_find("injuries", str(id)).get("stats", {}).get(s, 0.0))
	var strain := float(h.life.get("strain", 0.0))
	if strain >= float(setting("strain_broken")):
		m *= float(setting("broken_mult"))
	elif strain >= float(setting("strain_shaken")):
		m *= float(setting("shaken_mult"))
	if int(h.life.get("grief", 0)) > 0:
		m *= float(setting("grief_mult"))
	return m


# ---------------------------------------------------------------- grief

## What is left of a grief is kept in whole thousandths of a year (`life.grief`): a fraction counted down again and again does not
## come back from a save to the last digit, a whole number does.
const GRIEF_YEAR := 1000


## The heir `h` mourns `name`, dead: every stat is a little lower for a few years. The line told is added to `msgs`.
static func begin_grief(h: GameHeir, name: String, msgs: Array) -> void:
	h.life["grief"] = int(setting("grief_years")) * GRIEF_YEAR
	msgs.append(text("grief_begins", {"heir": h.name, "name": name, "share": GameText.num(_grief_share()), "years": GameText.num(int(setting("grief_years")))}))


## The state of the heir's grief, or "" with none.
static func grief_line(h: GameHeir) -> String:
	var n := int(h.life.get("grief", 0))
	if n <= 0:
		return ""
	return text("grief_line", {"share": GameText.num(_grief_share()), "years": GameText.num(ceili(float(n) / GRIEF_YEAR))})


static func _grief_share() -> int:
	return int(round((1.0 - float(setting("grief_mult"))) * 100.0))


# ---------------------------------------------------------------- after a fight (the battle screen asks)

## The battle screen has settled a fight: a badly hurt heir may be left with an injury, and a flight, a defeat survived or a hard win
## adds strain. Returns the lines told.
static func after_battle(d: GameDynasty, result: String) -> Array:
	var out: Array = []
	var h := d.heir
	if d.state != "life" or h == null:
		return out
	var hurt := float(h.hp) <= float(h.max_hp()) * float(setting("injury_hp_share"))
	var add := 0.0
	match result:
		"fled":
			add = float(setting("strain_flee"))
		"defeat":
			add = float(setting("strain_defeat"))
		"victory":
			if hurt:
				add = float(setting("strain_hard_win"))
	if add > 0.0:
		h.life["strain"] = clampf(float(h.life.get("strain", 0.0)) + add, 0.0, 100.0)
		out.append(text("strain_rises", {"heir": h.name, "n": GameText.num(int(h.life["strain"]))}))
	if hurt and result != "":
		var held: Array = h.life.get("injuries", [])
		var r := _dice(d, ["injury", h.id, h.battles_won, d.total_hunts, int(d.world.year)])
		if held.size() < int(setting("injury_max")) and r.randf() < float(setting("injury_chance")):
			var free: Array = data()["injuries"].filter(func(e): return str(e["id"]) not in held)
			if not free.is_empty():
				var inj: Dictionary = free[r.randi() % free.size()]
				held.append(str(inj["id"]))
				h.life["injuries"] = held
				out.append(text("injury_gained", {"heir": h.name, "name": inj["name"]}))
	for line in out:
		d._say(line)
	return out


static func injury_lines(h: GameHeir) -> Array:
	var out: Array = []
	for id in h.life.get("injuries", []):
		var inj := _find("injuries", str(id))
		var bits: Array = []
		for s in inj.get("stats", {}):
			bits.append("%s %d%%" % [str(s).to_upper(), int(round(float(inj["stats"][s]) * 100.0))])
		out.append({"id": str(id), "line": text("injury_line", {"name": inj.get("name", id), "effect": ", ".join(bits) if not bits.is_empty() else text("injury_no_effect")}),
			"cost": int(inj.get("cost", 0))})
	return out


static func treat_error(d: GameDynasty, id: String) -> String:
	var inj := _find("injuries", id)
	if inj.is_empty() or int(inj.get("cost", 0)) <= 0:
		return text("treat_none")
	if not d.world.has_service("temple"):
		return text("treat_temple")
	if d.heir.gold < int(inj["cost"]):
		return text("treat_gold", {"gold": GameText.num(int(inj["cost"]))})
	return ""


static func treat(d: GameDynasty, id: String) -> Dictionary:
	var why := treat_error(d, id)
	if why != "":
		return {"ok": false, "message": why}
	var inj := _find("injuries", id)
	d.heir.gold -= int(inj["cost"])
	(d.heir.life["injuries"] as Array).erase(id)
	_tidy(d.heir)
	var line := text("treated", {"heir": d.heir.name, "name": inj["name"]})
	d._say(line)
	return {"ok": true, "message": line}


static func strain_line(h: GameHeir) -> String:
	var n := float(h.life.get("strain", 0.0))
	var state := text("strain_calm")
	if n >= float(setting("strain_broken")):
		state = text("strain_broken")
	elif n >= float(setting("strain_shaken")):
		state = text("strain_shaken")
	return text("strain_line", {"n": GameText.num(int(n)), "state": state})


static func counsel_error(d: GameDynasty) -> String:
	if not d.world.has_service("temple"):
		return text("treat_temple")
	if d.heir.gold < int(setting("counsel_cost")):
		return text("treat_gold", {"gold": GameText.num(int(setting("counsel_cost")))})
	return ""


static func counsel(d: GameDynasty) -> Dictionary:
	var why := counsel_error(d)
	if why != "":
		return {"ok": false, "message": why}
	d.heir.gold -= int(setting("counsel_cost"))
	_ease(d.heir, float(setting("counsel_relief")))
	var line := text("counselled", {"heir": d.heir.name})
	d._say(line)
	return {"ok": true, "message": line}


static func _ease(h: GameHeir, n: float) -> void:
	if h.life.has("strain"):
		h.life["strain"] = maxf(0.0, float(h.life["strain"]) - n)
		if float(h.life["strain"]) <= 0.0:
			h.life.erase("strain")


static func _tidy(h: GameHeir) -> void:
	for k in h.life.keys():
		var v: Variant = h.life[k]
		if (typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_DICTIONARY) and v.is_empty():
			h.life.erase(k)


# ---------------------------------------------------------------- ambition (83)

## The ambition this heir dreams of: a pure function of the seed and the heir.
static func ambition_offer(d: GameDynasty) -> Dictionary:
	var list: Array = data()["ambitions"]
	var a: Dictionary = list[_dice(d, ["ambition", d.heir.id]).randi() % list.size()]
	return {"id": str(a["id"]), "words": str(a["words"]).format({"n": GameText.num(int(a["min"]))}), "n": int(a["min"])}


static func take_ambition(d: GameDynasty) -> Dictionary:
	if d.heir.life.has("ambition"):
		return {"ok": false, "message": text("ambition_open", {"words": d.heir.life["ambition"]["words"], "now": "?", "n": "?"})}
	var a := ambition_offer(d)
	d.heir.life["ambition"] = {"id": a["id"], "words": a["words"], "base": _ambition_now(d, a["id"]) if a["id"] == "beast" else 0}
	var line := text("ambition_taken", {"heir": d.heir.name, "words": a["words"]})
	d._say(line)
	return {"ok": true, "message": line}


static func _ambition_now(d: GameDynasty, id: String) -> int:
	var h := d.heir
	match str(_find("ambitions", id).get("what", "")):
		"house":
			var n := 0
			for k in d.house:
				n += int(d.house[k])
			return n
		"legend":
			return d.slain_bosses.size()
		"level":
			return h.level
		"gold":
			return h.gold
		"children":
			return h.children.size()
	return 0


## How far the open ambition is: {words, now, n, done} or {}.
static func ambition_state(d: GameDynasty) -> Dictionary:
	var a: Dictionary = d.heir.life.get("ambition", {})
	if a.is_empty():
		return a
	var def := _find("ambitions", str(a["id"]))
	if a.get("done", false):
		return {"words": a["words"], "now": int(def.get("min", 1)), "n": int(def.get("min", 1)), "done": true}
	var now := _ambition_now(d, str(a["id"])) - int(a.get("base", 0))
	return {"words": a["words"], "now": maxi(0, now), "n": int(def.get("min", 1)), "done": now >= int(def.get("min", 1))}


static func _check_ambition(d: GameDynasty, msgs: Array, say: bool = true) -> void:
	var a: Dictionary = d.heir.life.get("ambition", {})
	if a.is_empty() or a.get("done", false):
		return
	if not bool(ambition_state(d)["done"]):
		return
	a["done"] = true
	var gold := int(float(setting("ambition_gold")) * GameData.enemy_scale(d.gen))
	d.heir.gold += gold
	d._add_echo("ambition", str(a["id"]), text("ambition_echo", {"heir": d.heir.name}), float(setting("ambition_echo")))
	var line := text("ambition_done", {"heir": d.heir.name, "words": a["words"], "gold": GameText.num(gold)})
	msgs.append(line)
	if say:
		d._say(line)


# ---------------------------------------------------------------- hobby (84)

static func hobby(h: GameHeir) -> Dictionary:
	var v: Variant = h.life.get("hobby", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func choose_hobby(d: GameDynasty, id: String) -> Dictionary:
	var def := _find("hobbies", id)
	if def.is_empty() or d.state != "life":
		return {"ok": false, "message": text("hobby_none")}
	var had := hobby(d.heir)
	if not had.is_empty():
		var cost := int(setting("hobby_change_cost"))
		if d.heir.gold < cost:
			return {"ok": false, "message": text("hobby_change", {"gold": GameText.num(cost)})}
		d.heir.gold -= cost
	d.heir.life["hobby"] = {"id": id, "skill": 0}
	var line := text("hobby_chosen", {"heir": d.heir.name, "name": def["name"]})
	d._say(line)
	return {"ok": true, "message": line}


## A year spent on the hobby (the world clock passes a year, as Rest does). Returns {ok, message}.
static func practise(d: GameDynasty) -> Dictionary:
	var hb := hobby(d.heir)
	if hb.is_empty() or d.state != "life" or d.battle != null:
		return {"ok": false, "message": text("hobby_none")}
	var def := _find("hobbies", str(hb["id"]))
	hb["skill"] = mini(int(setting("hobby_max")), int(hb["skill"]) + 1)
	var gold := int(def.get("gold", 0)) * int(hb["skill"])
	d.heir.gold += gold
	_ease(d.heir, float(def.get("relief", 0)))
	var line := text("hobby_practised", {"heir": d.heir.name, "say": def["say"], "n": GameText.num(int(hb["skill"])), "gold": GameText.num(gold)})
	var msgs: Array = [line]
	var every := int(def.get("potion_every", 0))
	if every > 0 and int(hb["skill"]) % every == 0:
		d.heir.potions += 1
		msgs.append(text("hobby_potion"))
	d.pass_time(1.0, msgs)
	return {"ok": true, "message": line}


# ---------------------------------------------------------------- mentoring (85)

static func mentor_error(d: GameDynasty, i: int) -> String:
	var h := d.heir
	if d.state != "life" or d.battle != null:
		return text("cannot_step_down")
	if h.age < h.midlife_age():
		return text("mentor_young", {"age": GameText.num(int(h.midlife_age()))})
	if i < 0 or i >= h.children.size():
		return text("mentor_no_children", {"heir": h.name})
	var c: GameHeir = h.children[i]
	if int(c.life.get("mentored", 0)) >= int(setting("mentor_max")):
		return text("mentor_full", {"name": c.name, "heir": h.name})
	return ""


static func mentor(d: GameDynasty, i: int) -> Dictionary:
	var why := mentor_error(d, i)
	if why != "":
		return {"ok": false, "message": why}
	var h := d.heir
	var c: GameHeir = h.children[i]
	var best := "str"
	for s in GameHeir.STATS:
		if c.base_of(s) > c.base_of(best):
			best = s
	var n := snappedf(float(h.level) * float(setting("mentor_per_level")), 0.1)
	c.training[best] = float(c.training.get(best, 0.0)) + n
	c.life["mentored"] = int(c.life.get("mentored", 0)) + 1
	var line := text("mentored", {"heir": h.name, "name": c.name, "stat": best.to_upper(), "n": str(n)})
	d.pass_time(1.0, [line])
	return {"ok": true, "message": line}


# ---------------------------------------------------------------- stepping down (86)

static func step_down(d: GameDynasty) -> Dictionary:
	if d.state != "life" or d.battle != null or not d.can_retire():
		return {"ok": false, "message": text("cannot_step_down")}
	var h := d.heir
	d.saga["advisor"] = {"name": h.name, "level": h.level, "years": maxi(1, int(ceil(h.lifespan - h.age))), "class_id": h.class_id, "race_id": h.race_id}
	var line := text("steps_down", {"name": h.name, "age": GameText.num(int(h.age))})
	d._say(line)
	d._die("stepped down")
	return {"ok": true, "message": line}


static func advisor_line(d: GameDynasty) -> String:
	var a: Dictionary = d.saga.get("advisor", {})
	if a.is_empty():
		return text("advisor_none")
	return text("advisor_line", {"name": a["name"], "xp": GameText.num(_advisor_xp(a)), "years": GameText.num(int(a["years"]))})


static func _advisor_xp(a: Dictionary) -> int:
	return int(a.get("level", 1)) * int(setting("advisor_xp_per_level"))


# ---------------------------------------------------------------- last words (87)

## The death panel's choice, before the heir is named: kept until the new heir takes over.
static func choose_words(d: GameDynasty, id: String) -> Dictionary:
	if d.state != "succession" or _find("last_words", id).is_empty() or d.saga.has("last_words"):
		return {"ok": false, "message": ""}
	d.saga["last_words"] = id
	var line := text("words_chosen", {"heir": d.heir.name, "name": _find("last_words", id)["name"]})
	d._say(line)
	return {"ok": true, "message": line}


# ---------------------------------------------------------------- hooks

## Each whole year: strain eases, an ambition is checked, the advisor counsels and ages.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	var h := d.heir
	if d.state != "life" or h == null or years <= 0.0:
		return
	if not h.life.is_empty():
		_ease(h, float(setting("strain_decay")) * years)
		if h.life.has("grief"):
			h.life["grief"] = int(h.life["grief"]) - roundi(minf(years, float(setting("grief_years"))) * GRIEF_YEAR)
			if int(h.life["grief"]) <= 0:
				h.life.erase("grief")
				var line := text("grief_ends", {"heir": h.name})
				msgs.append(line)
				d._say(line)
		_check_ambition(d, msgs)
	var a: Dictionary = d.saga.get("advisor", {})
	if not a.is_empty():
		var told: Array = []
		for i in int(floor(years)):
			var xp := _advisor_xp(a)
			h.gain_xp(xp)
			told.append(text("advisor_teaches", {"name": a["name"], "xp": GameText.num(xp), "heir": h.name}))
			a["years"] = int(a["years"]) - 1
			if int(a["years"]) <= 0:
				told.append(text("advisor_dies", {"name": a["name"]}))
				d.saga.erase("advisor")
				break
		for m in told:
			msgs.append(m)
			d._say(m)


## The heir has died: an ambition met at the end still counts.
static func on_death(d: GameDynasty, msgs: Array) -> void:
	if d.heir != null and d.heir.life.has("ambition"):
		_check_ambition(d, msgs, false)   # GameDynasty._die says every line itself


## The new heir takes over: the last words are carried out.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	var id := str(d.saga.get("last_words", ""))
	if id == "":
		return
	d.saga.erase("last_words")
	match id:
		"will":
			var extra := int(float(d.last_death.get("gold", 0)) * float(setting("will_share")))
			c.gold += extra
			msgs.append(text("words_will", {"heir": c.name, "gold": GameText.num(extra)}))
		"blessing":
			c.fate_value *= 1.0 - float(setting("blessing_fate"))
			msgs.append(text("words_blessing", {"heir": c.name}))
		"words":
			var who := str(d.last_death.get("name", "")).get_slice(" ", 0)
			d._add_echo("glory", "words", text("words_echo", {"name": who}), float(setting("words_echo")))


# ---------------------------------------------------------------- saving

## A heir's saved life made safe.
static func load_life(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var inj: Array = []
	if typeof(v.get("injuries")) == TYPE_ARRAY:
		for id in v["injuries"]:
			if typeof(id) == TYPE_STRING and not _find("injuries", id).is_empty() and id not in inj:
				inj.append(id)
	if not inj.is_empty():
		out["injuries"] = inj.slice(0, int(setting("injury_max")))
	if typeof(v.get("strain")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v["strain"])) and float(v["strain"]) > 0.0:
		out["strain"] = clampf(float(v["strain"]), 0.0, 100.0)
	if typeof(v.get("grief")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v["grief"])) and float(v["grief"]) > 0.0:
		var left := roundi(clampf(float(v["grief"]), 0.0, float(int(setting("grief_years")) * GRIEF_YEAR)))
		if left > 0:
			out["grief"] = left
	var a: Variant = v.get("ambition")
	if typeof(a) == TYPE_DICTIONARY and not _find("ambitions", str(a.get("id", ""))).is_empty() and typeof(a.get("words")) == TYPE_STRING:
		out["ambition"] = {"id": str(a["id"]), "words": str(a["words"]), "base": int(a.get("base", 0)) if typeof(a.get("base")) in [TYPE_INT, TYPE_FLOAT] else 0}
		if (typeof(a.get("done")) == TYPE_BOOL and a.get("done")):
			out["ambition"]["done"] = true
	var hb: Variant = v.get("hobby")
	if typeof(hb) == TYPE_DICTIONARY and not _find("hobbies", str(hb.get("id", ""))).is_empty():
		out["hobby"] = {"id": str(hb["id"]), "skill": clampi(int(hb.get("skill", 0)) if typeof(hb.get("skill")) in [TYPE_INT, TYPE_FLOAT] else 0, 0, int(setting("hobby_max")))}
	if typeof(v.get("mentored")) in [TYPE_INT, TYPE_FLOAT]:
		out["mentored"] = clampi(int(v["mentored"]), 0, int(setting("mentor_max")))
	return out


## The house's part of a life (the advisor, last words not yet carried out), from a saved saga.
static func load_saga_into(v: Dictionary, out: Dictionary) -> void:
	var a: Variant = v.get("advisor")
	if typeof(a) == TYPE_DICTIONARY and typeof(a.get("name")) == TYPE_STRING:
		out["advisor"] = {"name": a["name"], "level": maxi(1, GameSaga._i(a.get("level"), 1)), "years": clampi(GameSaga._i(a.get("years"), 1), 1, 500)}
		if GameData.classes.has(str(a.get("class_id", ""))):   # the calling decides which council seat they take (GameCouncil)
			out["advisor"]["class_id"] = str(a["class_id"])
		if GameData.races.has(str(a.get("race_id", ""))):
			out["advisor"]["race_id"] = str(a["race_id"])
	if typeof(v.get("last_words")) == TYPE_STRING and not _find("last_words", v["last_words"]).is_empty():
		out["last_words"] = v["last_words"]


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["settings", "injuries", "ambitions", "hobbies", "last_words", "text"]:
		if not d.has(k):
			out.append("life.json has no %s" % k)
	if not out.is_empty():
		return out
	for inj in d["injuries"]:
		for s in inj.get("stats", {}):
			if s not in GameHeir.STATS or float(inj["stats"][s]) >= 0.0 or float(inj["stats"][s]) <= -0.5:
				out.append("injury %s: a stat must be one of %s and lower it by less than half" % [inj["id"], str(GameHeir.STATS)])
	for a in d["ambitions"]:
		if str(a.get("what", "")) not in ["house", "legend", "level", "gold", "children"] or int(a.get("min", 0)) <= 0:
			out.append("ambition %s: unknown 'what' or no min" % str(a.get("id")))
	for w in d["last_words"]:
		if str(w["id"]) not in ["will", "blessing", "words"]:
			out.append("last words %s: unknown" % str(w["id"]))
	if float(d["settings"]["strain_shaken"]) >= float(d["settings"]["strain_broken"]):
		out.append("strain_shaken must be below strain_broken")
	if int(d["settings"].get("grief_years", 0)) < 1 or float(d["settings"].get("grief_mult", 0.0)) <= 0.5 or float(d["settings"].get("grief_mult", 0.0)) >= 1.0:
		out.append("grief_years must be 1 or more and grief_mult between 0.5 and 1")
	return out
