## The Watch's part of a town's card in the Kingdom panel (GameWatch): who keeps the town and what they cost, how strong it stands, what is
## gathering against it, and the buttons to hire, train and let go. An occupied town shows the years left and the fight to win it back. A
## house still on the old laws is offered the new ones once, over its towns (`laws`). It draws what GameWatch reads and calls its actions.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameWatch.text(key, vals)


static func _num(n: int) -> String:
	return GameText.num(n)


## Over the list of towns: the new laws, while the house has not adopted them.
static func laws(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	if d.kingdom_gen >= GameKingdom.CURRENT or GameKingdom.holdings(d).is_empty():
		return
	var news := [GameWatch, GameLeague, GameCrown].filter(func(r): return d.kingdom_gen < r.LAWS)   # (each stage it has not adopted yet)
	for r in news:
		p._line(r.text("laws"))
	if p._asking == "adopt":
		p._ask(_t("adopt_ask", {"n": _num(int(GameWatch.data()["invasion"]["rest"]) - 1)}) if news[0] == GameWatch else news[-1].text("adopt_ask"), func(): p._asking = ""; p._act(GameKingdom.adopt(d)), "Adopt")
	else:
		p._button(_t("adopt") if news.size() > 1 else news[0].text("adopt"), func(): p._ask_first("adopt"), GameKingdom.young_error(d), "Adopt")


static func row(p: Control, h: Dictionary) -> void:
	var d: GameDynasty = p.dynasty
	if not GameWatch.laws(d):
		return
	var id := str(h["id"])
	var key: String = p._node(id)
	if GameWatch.occupied(h):
		_occupied(p, h, key)
		return
	var w := GameWatch.of(h)
	var n := int(w["n"])
	if n == 0:
		p._line(_t("none" if str(h["kind"]) == "town" else "none_open", {"town": h["name"]}))
	else:
		p._line(_t("line", {"n": _num(n), "grade": GameWatch.grade(int(w["grade"]))["one"], "town": h["name"], "pay": _num(GameWatch.wages(d, h)),
			"captain": _t("with_captain", {"name": GameWatch.captain_name(d, h)}) if int(w["captain"]) >= 0 else ""}))
		if GameKingdom.dues(d, h) - GameKingdom.reeve_of(d, h) + int(h["chest"]) < GameWatch.wages(d, h):
			_bad(p, _t("short_warn"), "Short_" + key)
	var st := GameWatch.stood(d, h)
	var parts: Array = GameDefence.LINES.filter(func(l): return float(st["lines"][l]) > 0.0).map(func(l): return _t("part_" + str(l), {"pct": p._pct(float(st["lines"][l]))}))
	if float(st["lines"].get("allies", 0.0)) > 0.0:
		parts.append(GameLeague.text("part_allies", {"pct": p._pct(float(st["lines"]["allies"]))}))
	p._reason(_t("defence", {"word": GameWatch.word(float(st["share"])), "pct": p._pct(float(st["share"])), "what": ", ".join(parts)}))
	var threat := GameWatch.threat(d)
	if str(threat.get("id", "")) == id:
		var who := GameKingdom.sentence(GameWatch.host(d))
		if GameWatch.waiting(d) != "":
			_bad(p, _t("waiting", {"who": who, "town": h["name"], "heir": d.heir.name}), "Threat_" + key)
			p._button(_t("decide"), func(): _decide(p), "", "Decide_" + key)
		else:
			_bad(p, _t("threat_card", {"who": who, "town": h["name"], "pct": p._pct(GameWatch.threat_odds(d))}), "Threat_" + key)
			p._reason(_t("threat_tip"))
	if p._open == id:
		_buttons(p, h, key)


static func _buttons(p: Control, h: Dictionary, key: String) -> void:
	var d: GameDynasty = p.dynasty
	var id := str(h["id"])
	var w := GameWatch.of(h)
	var n := int(w["n"])
	p._line(_t("heading"))
	var gold := GameWatch.hire_gold(d, h)
	p._button(_t("hire", {"n": _num(1), "gold": _num(gold)}), func(): p._act(GameWatch.hire(d, id)), GameWatch.hire_error(d, id), "Hire_" + key)
	if GameWatch.hire_error(d, id) == "":
		p._reason(_t("hire_chest" if GameWatch._chest_pays(h, gold) else "hire_purse", {"heir": d.heir.name}))
	p._reason(_t("full", {"n": _num(GameWatch.full(h, int(w["grade"]))), "grade": GameWatch.grade(int(w["grade"]))["one"]}))
	if n == 0:
		return
	var g := int(w["grade"])
	if g < GameWatch.data()["grades"].size() - 1:
		p._button(_t("raise", {"grade": GameWatch.grade(g + 1)["one"], "gold": _num(GameWatch.raise_gold(d, h))}), func(): p._act(GameWatch.raise_grade(d, id)), GameWatch.raise_error(d, id), "Raise_" + key)
	else:
		p._reason(_t("raise_top"))
	var has := int(w["captain"]) >= 0
	p._button(_t("captain_go", {"name": GameWatch.captain_name(d, h)}) if has else _t("captain", {"gold": _num(GameWatch._pay(d, 0, 0, true))}), func(): p._act(GameWatch.captain(d, id)), GameWatch.captain_error(d, id), "Captain_" + key)
	p._button(_t("dismiss", {"n": _num(1)}), func(): p._act(GameWatch.dismiss(d, id)), GameWatch._shut(d, id), "Dismiss_" + key)
	p._reason(_t("dismiss_tip"))


static func _occupied(p: Control, h: Dictionary, key: String) -> void:
	var d: GameDynasty = p.dynasty
	var id := str(h["id"])
	var left := GameWatch.years_left(h, GameKingdom._year(d))
	_bad(p, _t("taken_card_one" if left <= 1 else "taken_card", {"town": h["name"], "who": GameWatch.holder(d, h), "n": _num(left)}), "Taken_" + key)
	if GameKingdom.young_error(d) != "":
		p._reason(_t("taken_young", {"heir": d.heir.name, "age": _num(GameKingdom.ADULT)}))
	p._button(GameWatch.told_of(h, "free", {"town": h["name"]}) if GameWatch.ride(d, h) <= 0.0 else GameWatch.told_of(h, "free_ride", {"town": h["name"], "time": GameWatch.ride_words(d, h)}), func(): p._act(GameWatch.win_back(d, id)), GameWatch.win_back_error(d, id), "Free_" + key)


static func _bad(p: Control, words: String, node_name: String) -> void:
	var l: Label = p._wrapped(Kit.label(words, 15, Kit.bad()))
	l.name = node_name
	p._body.add_child(l)


## The waiting event over the panel, the same one the life screen shows.
static func _decide(p: Control) -> void:
	var e: Control = load("res://ui/play/event_panel.gd").new()
	e.name = "TownEvent"
	e.dynasty = p.dynasty
	e.on_change = func(): p._act({"ok": true})
	p.add_child(e)
