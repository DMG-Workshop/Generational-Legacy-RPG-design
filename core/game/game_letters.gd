## Letters from the dead (roadmap item 29; data/dynasty/letters.json). When the living heir reaches a milestone, finishes a goal or a stage
## of one, or meets a rival house for the first time, an ancestor the chronicle keeps in full leaves a short note, once per trigger, with
## a small gift (gold, potions, XP, or a blessing for the next fight). Who writes it, the words and the gift come from a keyed hash of the
## seed and the trigger: no die of the dynasty is drawn. A letter is only asked for by the screens (GameTitles.announce, the goals
## panel, the open world), so the autopilot gets none and no fight changes. The house keeps its letters in `GameDynasty.letters`
## (saved only once there is one). A house with no dead ancestor yet has nobody to write.
class_name GameLetters
extends RefCounted

const PATH := "res://data/dynasty/letters.json"
const KINDS := ["ach", "stage", "goal", "rival"]
const GIFTS := ["gold", "potions", "xp", "blessing"]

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


static func key_of(kind: String, key: String) -> String:
	return "%s:%s" % [kind, key]


static func has(d: GameDynasty, full_key: String) -> bool:
	for l in d.letters:
		if str(l.get("key", "")) == full_key:
			return true
	return false


## The ancestors who can write: the dead heirs the chronicle keeps in full, oldest first.
static func writers(d: GameDynasty) -> Array:
	return d.history.filter(func(r): return typeof(r) == TYPE_DICTIONARY and str(r.get("name", "")) != "")


## What a gift is worth to the heir now, as a plain line ("60 gold"). A blessing already laid is worth gold instead.
static func gift_line(d: GameDynasty, g: Dictionary) -> String:
	var amount := int(g.get("amount", 0))
	match str(g.get("kind", "")):
		"potions":
			return text("gift_potions", {"n": GameText.num(amount)})
		"xp":
			return text("gift_xp", {"n": GameText.num(amount * maxi(1, d.heir.level if d.heir != null else 1))})
		"blessing":
			var spell := str(g.get("spell", ""))
			if GameCasting.blessing(d).is_empty() and GameCasting.kind_of(spell) == "blessing":
				return text("gift_blessing", {"spell": str(GameCombat.spell(spell).get("name", spell))})
			amount = int(setting("fallback_gold"))
	return text("gift_gold", {"n": GameText.num(int(round(float(amount) * GameData.enemy_scale(d.gen))))})


## Lays a letter's gift on the living heir.
static func _give(d: GameDynasty, g: Dictionary) -> void:
	var amount := int(g.get("amount", 0))
	match str(g.get("kind", "")):
		"potions":
			d.heir.potions += amount
			return
		"xp":
			d.heir.gain_xp(amount * maxi(1, d.heir.level))
			return
		"blessing":
			var spell := str(g.get("spell", ""))
			if GameCasting.blessing(d).is_empty() and GameCasting.kind_of(spell) == "blessing":
				d.blessing = {"spell": spell, "fights": int(setting("blessing_fights")), "years": float(setting("blessing_years")),
					"year": d.world.year, "gen": d.gen, "level": 1}
				return
			amount = int(setting("fallback_gold"))   # a blessing is already laid: gold of about the same worth
	d.heir.gold += int(round(float(amount) * GameData.enemy_scale(d.gen)))


## Writes the letter for a trigger once: `kind` (ach, stage, goal, rival), `key` (the milestone, goal or event) and `what` (the words the
## letter uses for it). Returns the letter or {} (no heir, no ancestor, or one already written). The letter is only kept and told in the
## journal: its gift waits to be taken (`take`), so the screens asking for letters change nothing of the life.
static func deliver(d: GameDynasty, kind: String, key: String, what: String) -> Dictionary:
	if d == null or d.heir == null or d.state != "life" or not data()["triggers"].has(kind):
		return {}
	var full := key_of(kind, key)
	if has(d, full):
		return {}
	var from := writers(d)
	if from.is_empty():
		return {}
	var t: Dictionary = data()["triggers"][kind]
	var ancestor: Dictionary = from[_h([d.seed_value, "lw", full]) % from.size()]
	var lines: Array = t["lines"]
	var gifts: Array = t["gifts"]
	var words := str(lines[_h([d.seed_value, "ll", full]) % lines.size()]).format({"from": str(ancestor["name"]), "heir": d.heir.name, "what": what})
	var gift: Dictionary = (gifts[_h([d.seed_value, "lg", full]) % gifts.size()] as Dictionary).duplicate()
	if gift.has("amount"):
		gift["amount"] = int(gift["amount"])   # whole, as a saved letter reads back
	var letter := {"key": full, "from": str(ancestor["name"]), "from_gen": int(ancestor.get("gen", 0)), "gen": d.gen,
		"year": int(floor(d.world.year)), "text": words, "gift": gift, "taken": false}
	d.letters.append(letter)
	var cap := int(setting("max_kept"))
	if d.letters.size() > cap:
		d.letters = d.letters.slice(d.letters.size() - cap)
	d._say(text("arrives", {"from": letter["from"], "text": words}))
	return letter


## Whether the letter's gift can be taken now, and why not: "" when it can.
static func why_not(d: GameDynasty, l: Dictionary) -> String:
	if d.heir == null or d.state != "life":
		return text("not_alive")
	if bool(l.get("taken", false)):
		return text("taken")
	return ""


## The living heir takes a letter's gift (once). Returns {ok, text}.
static func take(d: GameDynasty, full_key: String) -> Dictionary:
	for l in d.letters:
		if str(l["key"]) != full_key:
			continue
		var why := why_not(d, l)
		if why != "":
			return {"ok": false, "text": why}
		var shown := gift_line(d, l["gift"])
		_give(d, l["gift"])
		l["taken"] = true
		var line := text("took", {"heir": d.heir.name, "from": str(l["from"]), "gift": shown})
		d._say(line)
		return {"ok": true, "text": line}
	return {"ok": false, "text": text("no_letter")}


## Letters whose gift is still waiting.
static func waiting(d: GameDynasty) -> int:
	return d.letters.filter(func(l): return not bool(l.get("taken", false))).size()


## The letters, newest first.
static func newest_first(d: GameDynasty) -> Array:
	var out := d.letters.duplicate()
	out.reverse()
	return out


static func signature(l: Dictionary) -> String:
	return text("sign", {"from": str(l.get("from", "")), "gen": GameText.num(int(l.get("from_gen", 0)))})


## A saved list of letters made safe: each a dictionary with a key, a sender and words; the rest whole numbers or text.
static func load_list(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	var seen := {}
	for e in v:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var key: Variant = e.get("key")
		if typeof(key) != TYPE_STRING or str(key) == "" or seen.has(key) or typeof(e.get("text")) != TYPE_STRING or typeof(e.get("from")) != TYPE_STRING:
			continue
		seen[key] = true
		out.append({"key": str(key), "from": str(e["from"]), "from_gen": _int(e.get("from_gen")), "gen": maxi(1, _int(e.get("gen"))),
			"year": _int(e.get("year")), "text": str(e["text"]), "gift": _gift(e.get("gift")), "taken": typeof(e.get("taken")) == TYPE_BOOL and bool(e["taken"])})
	return out.slice(maxi(0, out.size() - 200))


## A saved gift made safe: a known kind with a whole amount (or a blessing's spell); anything else is a small gift of gold.
static func _gift(v: Variant) -> Dictionary:
	if typeof(v) == TYPE_DICTIONARY and str(v.get("kind", "")) in GIFTS:
		if str(v["kind"]) == "blessing" and typeof(v.get("spell")) == TYPE_STRING:
			return {"kind": "blessing", "spell": str(v["spell"])}
		if str(v["kind"]) != "blessing" and typeof(v.get("amount")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v["amount"])) and float(v["amount"]) > 0.0:
			return {"kind": str(v["kind"]), "amount": int(v["amount"])}
	return {"kind": "gold", "amount": 20}


static func _int(v: Variant) -> int:
	return maxi(0, int(v)) if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) else 0


static func validate() -> Array:
	var bad: Array = []
	var s: Variant = data().get("settings")
	if typeof(s) != TYPE_DICTIONARY or typeof(s.get("max_kept")) not in [TYPE_INT, TYPE_FLOAT] or int(s["max_kept"]) < 1 or typeof(s.get("fallback_gold")) not in [TYPE_INT, TYPE_FLOAT] or float(s["fallback_gold"]) <= 0.0:
		bad.append("letters: settings.max_kept must be 1 or more and fallback_gold above 0")
	for k in ["arrives", "took", "taken", "not_alive", "no_letter", "gift_gold", "gift_potions", "gift_xp", "gift_blessing", "sign"]:
		if str(data().get("text", {}).get(k, "")) == "":
			bad.append("letters: the text '%s' is missing" % k)
	var triggers: Variant = data().get("triggers")
	if typeof(triggers) != TYPE_DICTIONARY:
		return bad + ["letters: no triggers"]
	for kind in KINDS:
		var t: Variant = triggers.get(kind)
		if typeof(t) != TYPE_DICTIONARY:
			bad.append("letters: no trigger '%s'" % kind)
			continue
		var lines: Variant = t.get("lines")
		if typeof(lines) != TYPE_ARRAY or (lines as Array).size() < 2:
			bad.append("letters %s: needs at least two lines" % kind)
		else:
			for l in lines:
				if str(l).strip_edges() == "":
					bad.append("letters %s: an empty line" % kind)
				elif not str(l).contains("{what}") and not str(l).contains("{heir}") and not str(l).contains("{from}"):
					bad.append("letters %s: a line names neither {what}, {heir} nor {from}: %s" % [kind, l])
		var gifts: Variant = t.get("gifts")
		if typeof(gifts) != TYPE_ARRAY or (gifts as Array).is_empty():
			bad.append("letters %s: needs at least one gift" % kind)
			continue
		for g in gifts:
			if typeof(g) != TYPE_DICTIONARY or str(g.get("kind", "")) not in GIFTS:
				bad.append("letters %s: a gift is not one of %s" % [kind, ", ".join(GIFTS)])
				continue
			if str(g["kind"]) == "blessing":
				if GameCasting.kind_of(str(g.get("spell", ""))) != "blessing":
					bad.append("letters %s: '%s' is not a blessing the shops cast" % [kind, g.get("spell", "")])
			elif typeof(g.get("amount")) not in [TYPE_INT, TYPE_FLOAT] or float(g["amount"]) <= 0.0:
				bad.append("letters %s: a %s gift needs an amount above 0" % [kind, g["kind"]])
	return bad
