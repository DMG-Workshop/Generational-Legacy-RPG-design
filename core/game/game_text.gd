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
