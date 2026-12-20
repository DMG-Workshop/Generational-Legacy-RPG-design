## Number formatting for player-facing text: counts at generation 999,999 and level 99,999 run
## to a dozen digits, so headers, labels and journal lines group them in thousands.
class_name GameText
extends RefCounted

static var _long_number: RegEx


## 1234567 -> "1,234,567".
static func num(n: int) -> String:
	var digits := str(n).trim_prefix("-")
	var out := ""
	var i := digits.length()
	while i > 3:
		out = "," + digits.substr(i - 3, 3) + out
		i -= 3
	return ("-" if n < 0 else "") + digits.substr(0, i) + out


## 1234 -> "+1,234", -1234 -> "-1,234".
static func signed(n: int) -> String:
	return ("+" if n >= 0 else "") + num(n)


## Groups every standalone whole number of four digits or more in a finished line, for text built
## elsewhere (the battle log): "hits the drake for 1234567." -> "hits the drake for 1,234,567."
static func group_numbers(text: String) -> String:
	if _long_number == null:
		_long_number = RegEx.create_from_string("(?<![\\w#])\\d{4,18}(?!\\w)")
	var out := ""
	var at := 0
	for m in _long_number.search_all(text):
		out += text.substr(at, m.get_start() - at) + num(int(m.get_string()))
		at = m.get_end()
	return out + text.substr(at)


## A name with its English indefinite article: "a Mage", "an Alchemist", "an Inheritor", "a Unicorn", "an hour".
## For a {placeholder} where the data line once read "a {cls}" and the name may start with a vowel.
static func a_an(word: String) -> String:
	return ("an " if uses_an(word) else "a ") + word


## Whether `word` takes "an": a vowel sound first (a, e, i, o, u, with the usual exceptions: a "you" or "w" sound
## such as Unicorn, Ewe or One takes "a"; a silent h such as hour or heir takes "an").
static func uses_an(word: String) -> bool:
	var w := word.strip_edges().to_lower()
	if w == "":
		return false
	if not (w.begins_with("unin") or w.begins_with("unim")):
		for p in ["uni", "use", "usu", "uti", "eu", "ewe", "one", "once"]:
			if w.begins_with(p):
				return false
	for p in ["hour", "heir", "honest", "honou", "honor"]:
		if w.begins_with(p):
			return true
	return w[0] in ["a", "e", "i", "o", "u"]


## The line with its first letter made a capital and the rest kept as written ("the Bargain Imp" -> "The Bargain Imp";
## "the Keeper of the Blood" stays "The Keeper of the Blood", unlike String.capitalize).
static func cap_first(s: String) -> String:
	return s if s == "" else s.substr(0, 1).to_upper() + s.substr(1)


static var _key_ref: RegEx
## The player's own keys for the open world's actions, {action: [key names]}, set by the input side when it installs
## them (WorldInput.install); empty, an action's keys are the data's (data/ui/input.json).
static var player_keys: Dictionary = {}
static var _data_keys: Dictionary = {}   # the data's actions, read once


## The key an open-world action is on now, for a line of help ("E"), or "" when it has none.
static func key_of(action: String) -> String:
	var keys: Variant = player_keys.get(action, null)
	if typeof(keys) != TYPE_ARRAY:
		if _data_keys.is_empty():
			_data_keys = GameData.load_json("res://data/ui/input.json").get("actions", {})
		keys = (_data_keys.get(action, {}) as Dictionary).get("keys", [])
	return str(keys[0]) if not (keys as Array).is_empty() else ""


## Fills each {key_<action>} in a line of help with the key that action is on now, so a hint names the key the player
## presses even after they change it: "press Use ({key_world_interact})" -> "press Use (E)". An unknown action is left.
static func fill_keys(line: String) -> String:
	if not "{key_" in line:
		return line
	if _key_ref == null:
		_key_ref = RegEx.create_from_string("\\{key_(world_\\w+)\\}")
	var out := line
	for m in _key_ref.search_all(line):
		var k := key_of(m.get_string(1))
		if k != "":
			out = out.replace(m.get_string(0), k)
	return out
