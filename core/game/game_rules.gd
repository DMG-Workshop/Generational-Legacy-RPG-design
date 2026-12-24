## Rules a mod may add, as data (data/rules/rules.json; docs/MODDING.md "Rules"). The game ships none, so with no
## mod every hook returns at once and nothing moves. A rule is
##   {"id", "when": <trigger>, "if": <condition>, "chance": 0..1, "then": [<effects>], "once": bool, "text": "journal line"}
## and runs no code: the condition is read by a tiny parser of our own (numbers, 'text', true/false, the named values
## in VALUES, the named functions in FUNCS, comparisons, + - * /, and/or/not, brackets). There are no loops, no
## member access ('.' is not even a character it reads) and no way to name anything outside those two lists, so a
## condition can only read the dynasty; it cannot reach the file system, the OS or any other code. The effects are a
## fixed vocabulary (EFFECTS), each calling a GameDynasty method the game already has. Every chance is rolled on dice
## keyed on the seed, the rule and the moment (never the dynasty's `rng`). `once` rules are remembered in
## GameDynasty.rule_state (saved as "rules" only once one has fired, loaded clean by `load_state`).
## `validate` (tools/check_data.gd) refuses a bad rule with a reason, so GameMods refuses a mod that brings one.
class_name GameRules
extends RefCounted

const PATH := "res://data/rules/rules.json"

## Where the game asks: year (GameDynasty._pass_years, once for each whole year crossed), battle_won and battle_lost
## (the end of GameDynasty.finish_battle, while the heir lives), succession (the end of choose_heir) and arrive (a town
## or place reached: GameDynasty.travel, and the open world's GameSandbox._arrive).
const TRIGGERS := ["year", "battle_won", "battle_lost", "succession", "arrive"]

## The values a condition may read, and their kinds.
const VALUES := {
	"gold": "number", "level": "number", "age": "number", "generation": "number", "year": "number",
	"battles_won": "number", "hunts": "number", "roster": "number", "party": "number", "potions": "number",
	"hp_share": "number", "place": "text", "weather": "text", "class": "text", "race": "text",
}

## The functions a condition may call: [argument kinds, result kind].
const FUNCS := {
	"has_flag": [["text"], "bool"], "has_item": [["text"], "bool"], "visited": [["text"], "bool"],
	"house": [["text"], "number"], "min": [["number", "number"], "number"], "max": [["number", "number"], "number"],
}

## The effects a rule may have, and what each takes.
const EFFECTS := {"gold": "whole number", "xp": "whole number above 0", "heal": "share above 0 and at most 1",
	"flag": "flag name", "event": "event id", "item": "item id", "say": "line of text"}

const KEYS := ["id", "when", "if", "chance", "then", "once", "text"]
const PLACEHOLDERS := ["heir", "house", "place", "gen", "year"]
const OPS := ["==", "!=", "<=", ">=", "<", ">", "+", "-", "*", "/", "(", ")", ","]
const NAME_CHARS := "abcdefghijklmnopqrstuvwxyz_0123456789"

static var enabled := true        # tests turn it off to compare a run without the hooks
static var _cache: Dictionary = {}
static var _parsed: Dictionary = {}   # condition text -> parse result


static func reset() -> void:
	_cache = {}
	_parsed = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var v: Variant = GameData.load_json(PATH)
		_cache = v if typeof(v) == TYPE_DICTIONARY else {"settings": {}, "text": {}, "rules": []}
	return _cache


static func setting(key: String, fallback: int) -> int:
	var s: Variant = data().get("settings", {})
	return int(s.get(key, fallback)) if typeof(s) == TYPE_DICTIONARY and typeof(s.get(key)) in [TYPE_INT, TYPE_FLOAT] else fallback


static func rules() -> Array:
	var r: Variant = data().get("rules", [])
	return r if typeof(r) == TYPE_ARRAY else []


# ---------------------------------------------------------------- firing

## Runs every rule of `trigger` that applies now; their lines go into the journal and onto `msgs`. `key` names the
## moment for the dice (the year for `year`); "" lets the hook make it from the dynasty. Nothing at all with no rules.
static func fire(d: GameDynasty, trigger: String, msgs: Array, key: String = "") -> void:
	if not enabled or rules().is_empty() or d.state != "life":
		return
	if key == "":
		key = moment(d, trigger)
	for r in rules():
		if d.state != "life":
			return
		if typeof(r) != TYPE_DICTIONARY or str(r.get("when", "")) != trigger or not rule_problems(r).is_empty():
			continue
		var id := str(r["id"])
		if bool(r.get("once", false)) and fired(d, id):
			continue
		if not holds(d, str(r.get("if", ""))):
			continue
		var chance := float(r.get("chance", 1.0))
		if chance < 1.0 and dice(d, id, key).randf() >= chance:
			continue
		if bool(r.get("once", false)):
			_remember(d, id)
		_say(d, _fill(d, str(r["text"])), msgs)
		for e in r["then"]:
			_apply(d, e, msgs)


## The year trigger, called from _pass_years: once for each whole year the `years` just passed crossed.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if not enabled or rules().is_empty() or years <= 0.0:
		return
	var end := d.world.year
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		fire(d, "year", msgs, "year:%d" % y)


## What makes a moment of a trigger its own for the dice: the same state, the same roll.
static func moment(d: GameDynasty, trigger: String) -> String:
	match trigger:
		"succession":
			return "gen:%d" % d.gen
		"arrive":
			return "arrive:%s:%s:%d" % [d.world.location, str(snappedf(d.world.year, 0.001)), d.world.visited.size()]
	return "%s:%d:%d:%d:%d:%s" % [trigger, d.gen, d.heir.id, d.total_hunts, d.heir.battles_won, str(snappedf(d.world.year, 0.001))]


static func dice(d: GameDynasty, id: String, key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "rules", id, key])
	return r


static func fired(d: GameDynasty, id: String) -> bool:
	return typeof(d.rule_state.get("once")) == TYPE_ARRAY and (d.rule_state["once"] as Array).has(id)


static func _remember(d: GameDynasty, id: String) -> void:
	if typeof(d.rule_state.get("once")) != TYPE_ARRAY:
		d.rule_state["once"] = []
	d.rule_state["once"].append(id)


static func _say(d: GameDynasty, line: String, msgs: Array) -> void:
	if line == "":
		return
	d._say(line)
	msgs.append(line)


static func _fill(d: GameDynasty, line: String) -> String:
	return line.format({"heir": d.heir.name, "house": d.dynasty_name, "place": str(GameWorld.place(d.world.location).get("name", d.world.location)),
		"gen": d.gen, "year": int(d.world.year) + 1})


static func _apply(d: GameDynasty, e: Dictionary, msgs: Array) -> void:
	var k: String = str(e.keys()[0])
	var v: Variant = e[k]
	match k:
		"gold":
			d.heir.gold = maxi(0, d.heir.gold + int(v))
		"xp":
			if d.heir.gain_xp(int(v)) > 0:
				_say(d, str(data().get("text", {}).get("level_up", "")).format({"name": d.heir.name, "level": d.heir.level}), msgs)
		"heal":
			d.heir.hp = mini(d.heir.max_hp(), d.heir.hp + int(ceil(float(d.heir.max_hp()) * float(v))))
		"flag":
			var out: Array = []
			d.set_flag(str(v), out)
			for m in out:
				_say(d, str(m), msgs)
		"event":
			if not d.has_pending_event():
				GameEvents.begin(d, str(v), "rule")
		"item":
			_say(d, d.give_item(str(v)), msgs)
		"say":
			_say(d, _fill(d, str(v)), msgs)


# ---------------------------------------------------------------- saved state

## The saved state cleaned: {once: [rule ids]} of text, each once, at most max_once_saved; anything else dropped.
static func load_state(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY or typeof(v.get("once")) != TYPE_ARRAY:
		return {}
	var ids: Array = []
	for x in v["once"]:
		if typeof(x) == TYPE_STRING and _id_ok(str(x)) and not ids.has(str(x)) and ids.size() < setting("max_once_saved", 256):
			ids.append(str(x))
	return {} if ids.is_empty() else {"once": ids}


static func _id_ok(id: String) -> bool:
	if id == "" or id.length() > 64:
		return false
	for c in id:
		if not NAME_CHARS.contains(c):
			return false
	return true


# ---------------------------------------------------------------- conditions

## True when the condition holds for `d` ("" always holds; one that does not parse never does).
static func holds(d: GameDynasty, src: String) -> bool:
	if src.strip_edges() == "":
		return true
	var p := parse(src)
	if not p["ok"]:
		return false
	var v: Variant = _eval(d, p["ast"])
	return typeof(v) == TYPE_BOOL and v


## A condition read: {ok, ast, error}. Every name is checked here, and the kinds (a number, text, true or false) of
## every part, so a condition that parses cannot go wrong when it is asked.
static func parse(src: String) -> Dictionary:
	if _parsed.has(src):
		return _parsed[src]
	var out := _parse(src)
	if _parsed.size() > 512:
		_parsed = {}
	_parsed[src] = out
	return out


static func _parse(src: String) -> Dictionary:
	if src.length() > setting("max_condition_length", 300):
		return _bad("it is longer than %d characters" % setting("max_condition_length", 300))
	var toks: Variant = _tokens(src)
	if typeof(toks) == TYPE_STRING:
		return _bad(toks)
	if (toks as Array).size() > setting("max_tokens", 96):
		return _bad("it has more than %d parts" % setting("max_tokens", 96))
	var st := {"t": toks, "i": 0, "err": "", "depth": 0}
	var ast: Variant = _or(st)
	if st["err"] == "" and st["i"] < (toks as Array).size():
		st["err"] = "unexpected '%s'" % str(toks[st["i"]][1])
	if st["err"] != "":
		return _bad(st["err"])
	var kind := _kind(ast)
	if kind.begins_with("!"):
		return _bad(kind.substr(1))
	if kind != "bool":
		return _bad("it must be true or false, not %s" % _kind_word(kind))
	return {"ok": true, "ast": ast, "error": ""}


static func _bad(why: String) -> Dictionary:
	return {"ok": false, "ast": null, "error": why}


## The parts of a condition: [[kind, value]], or the text of what is wrong.
static func _tokens(src: String) -> Variant:
	var out: Array = []
	var i := 0
	while i < src.length():
		var c := src[i]
		if c in [" ", "\t", "\n"]:
			i += 1
		elif c == "'" or c == "\"":
			var j := src.find(c, i + 1)
			if j < 0:
				return "a text is not closed"
			out.append(["str", src.substr(i + 1, j - i - 1)])
			i = j + 1
		elif c.is_valid_int():
			var j := i
			while j < src.length() and (src[j].is_valid_int() or src[j] == "."):
				j += 1
			var n := src.substr(i, j - i)
			if not n.is_valid_float() or n.count(".") > 1:
				return "'%s' is not a number" % n
			out.append(["num", float(n)])
			i = j
		elif NAME_CHARS.contains(c.to_lower()) and c == c.to_lower():
			var j := i
			while j < src.length() and NAME_CHARS.contains(src[j]):
				j += 1
			out.append(["name", src.substr(i, j - i)])
			i = j
		else:
			var two := src.substr(i, 2)
			if two in OPS:
				out.append(["op", two])
				i += 2
			elif c in OPS:
				out.append(["op", c])
				i += 1
			else:
				return "the character '%s' is not allowed" % c
	return out


static func _peek(st: Dictionary) -> Array:
	return st["t"][st["i"]] if st["i"] < st["t"].size() else ["end", ""]


static func _is(st: Dictionary, kind: String, value: String) -> bool:
	var t := _peek(st)
	return t[0] == kind and str(t[1]) == value


static func _or(st: Dictionary) -> Variant:
	var a: Variant = _and(st)
	while st["err"] == "" and _is(st, "name", "or"):
		st["i"] += 1
		a = ["or", a, _and(st)]
	return a


static func _and(st: Dictionary) -> Variant:
	var a: Variant = _not(st)
	while st["err"] == "" and _is(st, "name", "and"):
		st["i"] += 1
		a = ["and", a, _not(st)]
	return a


static func _not(st: Dictionary) -> Variant:
	if _is(st, "name", "not"):
		st["i"] += 1
		return _deeper(st, func(): return ["not", _not(st)])
	return _cmp(st)


static func _cmp(st: Dictionary) -> Variant:
	var a: Variant = _sum(st)
	var t := _peek(st)
	if st["err"] == "" and t[0] == "op" and t[1] in ["==", "!=", "<=", ">=", "<", ">"]:
		st["i"] += 1
		a = ["cmp", t[1], a, _sum(st)]
		var u := _peek(st)
		if st["err"] == "" and u[0] == "op" and u[1] in ["==", "!=", "<=", ">=", "<", ">"]:
			st["err"] = "comparisons cannot be chained: join them with and"
	return a


static func _sum(st: Dictionary) -> Variant:
	var a: Variant = _term(st)
	while st["err"] == "" and (_is(st, "op", "+") or _is(st, "op", "-")):
		var op: String = _peek(st)[1]
		st["i"] += 1
		a = ["arith", op, a, _term(st)]
	return a


static func _term(st: Dictionary) -> Variant:
	var a: Variant = _unary(st)
	while st["err"] == "" and (_is(st, "op", "*") or _is(st, "op", "/")):
		var op: String = _peek(st)[1]
		st["i"] += 1
		a = ["arith", op, a, _unary(st)]
	return a


static func _unary(st: Dictionary) -> Variant:
	if _is(st, "op", "-"):
		st["i"] += 1
		return _deeper(st, func(): return ["neg", _unary(st)])
	return _atom(st)


static func _deeper(st: Dictionary, f: Callable) -> Variant:
	st["depth"] += 1
	if st["depth"] > setting("max_depth", 24):
		st["err"] = "it is nested too deeply"
		return ["bool", false]
	var out: Variant = f.call()
	st["depth"] -= 1
	return out


static func _atom(st: Dictionary) -> Variant:
	if st["err"] != "":
		return ["bool", false]
	var t := _peek(st)
	st["i"] += 1
	match t[0]:
		"num":
			return ["num", t[1]]
		"str":
			return ["str", t[1]]
		"op":
			if t[1] == "(":
				var inner: Variant = _deeper(st, func(): return _or(st))
				if st["err"] == "" and not _is(st, "op", ")"):
					st["err"] = "a bracket is not closed"
				st["i"] += 1
				return inner
		"name":
			var n := str(t[1])
			if n == "true" or n == "false":
				return ["bool", n == "true"]
			if n in ["and", "or", "not"]:
				st["err"] = "'%s' needs something before or after it" % n
				return ["bool", false]
			if _is(st, "op", "("):
				if not FUNCS.has(n):
					st["err"] = "unknown function '%s'" % n
					return ["bool", false]
				st["i"] += 1
				var args: Array = []
				if not _is(st, "op", ")"):
					args.append(_deeper(st, func(): return _or(st)))
					while st["err"] == "" and _is(st, "op", ","):
						st["i"] += 1
						args.append(_deeper(st, func(): return _or(st)))
				if st["err"] == "" and not _is(st, "op", ")"):
					st["err"] = "the call to %s is not closed" % n
				st["i"] += 1
				return ["call", n, args]
			if not VALUES.has(n):
				st["err"] = "unknown value '%s'" % n
				return ["bool", false]
			return ["val", n]
	st["err"] = "unexpected '%s'" % str(t[1]) if t[0] != "end" else "it ends too soon"
	return ["bool", false]


## The kind of a part: number, text or bool, or "!" and what is wrong.
static func _kind(a: Array) -> String:
	match a[0]:
		"num":
			return "number"
		"str":
			return "text"
		"bool":
			return "bool"
		"val":
			return VALUES[a[1]]
		"neg":
			return _need(_kind(a[1]), "number", "a minus sign")
		"not":
			return _need(_kind(a[1]), "bool", "not")
		"and", "or":
			var x := _need(_kind(a[1]), "bool", a[0])
			return x if x.begins_with("!") else _need(_kind(a[2]), "bool", a[0])
		"arith":
			var x := _need(_kind(a[2]), "number", "'%s'" % a[1])
			return x if x.begins_with("!") else _need(_kind(a[3]), "number", "'%s'" % a[1])
		"cmp":
			var l := _kind(a[2])
			var r := _kind(a[3])
			if l.begins_with("!"):
				return l
			if r.begins_with("!"):
				return r
			if l != r:
				return "!'%s' compares %s with %s" % [a[1], _kind_word(l), _kind_word(r)]
			if a[1] not in ["==", "!="] and l != "number":
				return "!'%s' needs numbers" % a[1]
			return "bool"
		"call":
			var sig: Array = FUNCS[a[1]]
			if a[2].size() != sig[0].size():
				return "!%s takes %d value%s" % [a[1], sig[0].size(), "" if sig[0].size() == 1 else "s"]
			for i in a[2].size():
				var k := _need(_kind(a[2][i]), sig[0][i], a[1])
				if k.begins_with("!"):
					return k
			if a[1] == "house" and a[2][0][0] == "str" and a[2][0][1] not in GameHouse.TRACKS:
				return "!house knows no track '%s'" % a[2][0][1]
			return sig[1]
	return "!a part it cannot read"


static func _need(got: String, want: String, what: String) -> String:
	if got.begins_with("!"):
		return got
	return want if got == want else "!%s needs %s, not %s" % [what, _kind_word(want), _kind_word(got)]


static func _kind_word(k: String) -> String:
	return {"number": "a number", "text": "text", "bool": "true or false"}.get(k, k)


static func _eval(d: GameDynasty, a: Array) -> Variant:
	match a[0]:
		"num", "str", "bool":
			return a[1]
		"val":
			return value(d, a[1])
		"neg":
			return -float(_eval(d, a[1]))
		"not":
			return not bool(_eval(d, a[1]))
		"and":
			return bool(_eval(d, a[1])) and bool(_eval(d, a[2]))
		"or":
			return bool(_eval(d, a[1])) or bool(_eval(d, a[2]))
		"arith":
			var l := float(_eval(d, a[2]))
			var r := float(_eval(d, a[3]))
			match a[1]:
				"+":
					return l + r
				"-":
					return l - r
				"*":
					return l * r
				"/":
					return 0.0 if r == 0.0 else l / r
		"cmp":
			var l: Variant = _eval(d, a[2])
			var r: Variant = _eval(d, a[3])
			if typeof(l) == TYPE_STRING or typeof(r) == TYPE_STRING:
				var same := typeof(l) == typeof(r) and str(l) == str(r)
				return same if a[1] == "==" else (not same if a[1] == "!=" else false)
			var x := float(l)
			var y := float(r)
			match a[1]:
				"==":
					return x == y
				"!=":
					return x != y
				"<":
					return x < y
				">":
					return x > y
				"<=":
					return x <= y
				">=":
					return x >= y
		"call":
			return call_fn(d, a[1], a[2].map(func(x): return _eval(d, x)))
	return null


## One of VALUES for `d`, read only.
static func value(d: GameDynasty, n: String) -> Variant:
	var h := d.heir
	match n:
		"gold":
			return float(h.gold)
		"level":
			return float(h.level)
		"age":
			return float(int(h.age))
		"generation":
			return float(d.gen)
		"year":
			return float(int(d.world.year) + 1)
		"battles_won":
			return float(h.battles_won)
		"hunts":
			return float(d.total_hunts)
		"roster":
			return float(d.roster.size())
		"party":
			return float(d.party.members.size())
		"potions":
			return float(h.potions)
		"hp_share":
			return float(h.hp) / float(maxi(1, h.max_hp()))
		"place":
			return str(d.world.location)
		"weather":
			return str(d.world.weather_id)
		"class":
			return str(h.class_id)
		"race":
			return str(h.race_id)
	return null


## One of FUNCS for `d`, read only.
static func call_fn(d: GameDynasty, n: String, args: Array) -> Variant:
	match n:
		"has_flag":
			return d.flags.has(str(args[0]))
		"has_item":
			return d.heir.inventory.has(str(args[0])) or d.heir.equipment.values().has(str(args[0]))
		"visited":
			return d.world.visited.has(str(args[0]))
		"house":
			return float(GameHouse.level(d, str(args[0]))) if str(args[0]) in GameHouse.TRACKS else 0.0
		"min":
			return minf(float(args[0]), float(args[1]))
		"max":
			return maxf(float(args[0]), float(args[1]))
	return null


# ---------------------------------------------------------------- checks

## What is wrong with one rule ([] when it is sound).
static func rule_problems(r: Variant) -> Array:
	var out: Array = []
	if typeof(r) != TYPE_DICTIONARY:
		return ["a rule must be a table"]
	var id := str(r.get("id", ""))
	var who := "rule %s" % id
	if typeof(r.get("id")) != TYPE_STRING or not _id_ok(id):
		out.append("%s: its id must be lower-case letters, digits and _" % who)
	for k in r:
		if str(k) not in KEYS:
			out.append("%s: unknown key '%s'" % [who, k])
	if str(r.get("when", "")) not in TRIGGERS or typeof(r.get("when")) != TYPE_STRING:
		out.append("%s: unknown trigger '%s' (one of %s)" % [who, str(r.get("when", "")), ", ".join(TRIGGERS)])
	if r.has("if"):
		if typeof(r["if"]) != TYPE_STRING:
			out.append("%s: its condition must be text" % who)
		elif str(r["if"]).strip_edges() != "":
			var p := parse(str(r["if"]))
			if not p["ok"]:
				out.append("%s: its condition is refused: %s" % [who, p["error"]])
	if r.has("chance") and (typeof(r["chance"]) not in [TYPE_INT, TYPE_FLOAT] or float(r["chance"]) < 0.0 or float(r["chance"]) > 1.0):
		out.append("%s: its chance must be a number from 0 to 1" % who)
	if r.has("once") and typeof(r["once"]) != TYPE_BOOL:
		out.append("%s: once must be true or false" % who)
	var line: Variant = r.get("text")
	if typeof(line) != TYPE_STRING or str(line).strip_edges() == "":
		out.append("%s: it has no text for the journal" % who)
	else:
		out.append_array(_text_problems(who, str(line)))
	var then: Variant = r.get("then")
	if typeof(then) != TYPE_ARRAY or (then as Array).is_empty():
		out.append("%s: then must be a list of at least one effect" % who)
	elif (then as Array).size() > setting("max_effects", 8):
		out.append("%s: it has more than %d effects" % [who, setting("max_effects", 8)])
	else:
		for e in then:
			out.append_array(effect_problems(who, e))
	return out


static func _text_problems(who: String, line: String) -> Array:
	var out: Array = []
	if line.length() > setting("max_text_length", 400):
		out.append("%s: a line is longer than %d characters" % [who, setting("max_text_length", 400)])
	var at := line.find("{")
	while at >= 0:
		var end := line.find("}", at)
		var name := line.substr(at + 1, end - at - 1) if end > at else ""
		if name not in PLACEHOLDERS:
			out.append("%s: unknown placeholder {%s} (known: %s)" % [who, name, ", ".join(PLACEHOLDERS)])
		at = line.find("{", at + 1)
	return out


static func effect_problems(who: String, e: Variant) -> Array:
	if typeof(e) != TYPE_DICTIONARY or (e as Dictionary).size() != 1:
		return ["%s: an effect must be a table of one key, such as {\"gold\": 10}" % who]
	var k := str(e.keys()[0])
	var v: Variant = e[k]
	if not EFFECTS.has(k):
		return ["%s: unknown effect '%s' (one of %s)" % [who, k, ", ".join(EFFECTS.keys())]]
	var num := typeof(v) in [TYPE_INT, TYPE_FLOAT]
	var whole := num and float(v) == floorf(float(v)) and absf(float(v)) <= 1000000.0
	var ok := true
	match k:
		"gold":
			ok = whole
		"xp":
			ok = whole and float(v) > 0.0
		"heal":
			ok = num and float(v) > 0.0 and float(v) <= 1.0
		"flag":
			ok = typeof(v) == TYPE_STRING and _id_ok(str(v))
		"say":
			ok = typeof(v) == TYPE_STRING and str(v).strip_edges() != ""
			if ok:
				return _text_problems(who, str(v))
		"event":
			if typeof(v) != TYPE_STRING:
				ok = false
			else:
				var ev := GameEvents.event_def(str(v))
				if ev.is_empty():
					return ["%s: no event '%s' in data/events/events.json" % [who, v]]
				if bool(ev.get("raid", false)) or bool(ev.get("kingdom", false)):
					return ["%s: the event '%s' is a raid, which comes by its own rules" % [who, v]]
		"item":
			if typeof(v) != TYPE_STRING:
				ok = false
			elif GameItems.item_def(str(v)).is_empty():
				return ["%s: no item '%s' in data/items/items.json" % [who, v]]
	return [] if ok else ["%s: the effect %s must be a %s" % [who, k, EFFECTS[k]]]


## Every problem in the rules as the data has them now (the mods in play included). Reads the file afresh, so a
## set of mods checked in the same run is checked as it patches the file.
static func validate() -> Array:
	var out: Array = []
	var v: Variant = GameData.load_json(PATH)
	if typeof(v) != TYPE_DICTIONARY:
		return ["rules.json does not parse as a table"]
	for k in ["settings", "text"]:
		if typeof(v.get(k)) != TYPE_DICTIONARY:
			out.append("rules.json: %s must be a table" % k)
	if typeof(v.get("rules")) != TYPE_ARRAY:
		return out + ["rules.json: rules must be a list"]
	if typeof(v.get("text")) == TYPE_DICTIONARY and typeof(v["text"].get("level_up")) != TYPE_STRING:
		out.append("rules.json: text.level_up is missing")
	var list: Array = v["rules"]
	var limit := int(v.get("settings", {}).get("max_rules", 64)) if typeof(v.get("settings")) == TYPE_DICTIONARY else 64
	if list.size() > limit:
		out.append("rules.json: more than %d rules" % limit)
	var seen := {}
	for r in list:
		out.append_array(rule_problems(r))
		if typeof(r) == TYPE_DICTIONARY:
			var id := str(r.get("id", ""))
			if seen.has(id):
				out.append("rule %s: the id is used twice" % id)
			seen[id] = true
	return out
