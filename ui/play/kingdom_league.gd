## The league's part of the Kingdom panel (GameLeague): the towns the house deals with, a card each (who speaks for it, the bond, what it
## needs, its pact) with the buttons behind "Deal with it"; the town the heir stands in; the other towns the family knows, behind a button;
## and the envoy who waits for an answer. `row` adds to the card of a town of the house's what trade brings it and the riders that could stand
## with it. It draws what GameLeague reads and calls its actions. Nothing here for a house on older laws or with no town and no dealings.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const Watch := preload("res://ui/play/kingdom_watch.gd")
const OTHERS := "?"   # `_deal` while the list of the other known towns is open


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameLeague.text(key, vals)


static func _num(n: int) -> String:
	return GameText.num(n)


static func _b(key: String) -> String:
	return _num(int(GameLeague.data()["bond"][key]))


static func section(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	if not GameLeague.laws(d) or (GameKingdom.holdings(d).is_empty() and GameLeague.pacts(d).is_empty()):
		return
	var list := GameLeague.pacts(d)
	p._heading(_t("heading", {"n": _num(list.size()), "max": _num(int(GameLeague.data()["limits"]["pacts"]))}), _t("tip"))
	var asks := GameLeague.waiting(d)
	if asks != "":
		Watch._bad(p, _t("asks_line", {"town": GameLeague.pact(d, asks)["name"], "ask": GameLeague.ask_words(d)}), "AllyAsks")
		p._button(_t("decide"), func(): Watch._decide(p), "", "HearEnvoy")
	for q in list:
		_card(p, q)
	var here: String = p.place
	if here != "" and GameLeague.pact(d, here).is_empty() and GameLeague.deal_error(d, here, here) == "":
		_card(p, GameLeague.view(d, here))
	elif list.is_empty():
		p._line(_t("none"), true)
	if not GameKingdom.holdings(d).is_empty():
		_others(p)


static func _card(p: Control, q: Dictionary) -> void:
	var d: GameDynasty = p.dynasty
	var id := str(q["id"])
	var key: String = p._node(id)
	if str(q["kind"]) == "broken":
		p._line(_t("broken_line", {"town": q["name"], "year": _num(int(q["until"]))}), true)
		return
	var who := GameLeague.profile(d, id)
	var open: bool = p._deal == id
	var head := HBoxContainer.new()
	head.name = "Pact_" + key
	head.add_theme_constant_override("separation", 8)
	p._body.add_child(head)
	var l: Label = p._wrapped(Kit.label(_t("card", {"town": q["name"], "kind": _t("kind_" + str(q["kind"]), {"year": _num(int(q["since"]))}), "title": who["title"], "ruler": who["ruler"],
		"temper": GameLeague.data()["tempers"][who["temper"]]["name"]}), 16))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	var b := Kit.button(_t("hide" if open else "deal"), func(): _open(p, "" if open else id, "Deal_" + key), Vector2(120, 44))
	b.name = "Deal_" + key
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(b)
	var next: String = {"met": _t("next_met", {"n": _num(int(GameLeague.data()["trade"]["at"]))}), "trade": _t("next_trade", {"n": _num(int(GameLeague.data()["ally"]["at"])), "years": _num(int(GameLeague.data()["ally"]["years"]))}),
		"ally": _t("next_ally", {"n": _b("end")})}[q["kind"]]
	p._line(_t("bond", {"n": _num(int(q["bond"])), "next": next}))
	var bar := Kit.bar(Kit.ACCENT, 100.0, float(q["bond"]), Vector2(0, 14))
	bar.name = "Bond_" + key
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p._body.add_child(bar)
	if GameLeague.trades(q):
		var to := GameLeague.helps(d, q)
		if not to.is_empty():
			var helped := GameLeague.partners(d, to)
			p._reason(_t("trade_line", {"town": to["name"], "gold": _num(GameLeague.trade_gold(d, to, GameKingdom.own_dues(d, to)) / helped.size())}) if q in helped else _t("trade_idle", {"n": _num(helped.size())}))
	if str(q["kind"]) == "ally":
		var to := str(q["rides"])
		p._reason(_t("aid_riding", {"town": GameKingdom.holding(d, to)["name"]}) if to != "" else (_t("aid_ready") if GameLeague.aid_wait(d, q) < 0 else _t("aid_wait", {"year": _num(GameLeague.aid_wait(d, q))})))
	var wait := GameLeague.need_wait(d, q)
	p._reason(_t("need_line", {"need": GameLeague.need_text(d, q)}) if wait < 0 else _t("need_done", {"year": _num(wait)}))
	if open:
		_buttons(p, q, key)


static func _buttons(p: Control, q: Dictionary, key: String) -> void:
	var d: GameDynasty = p.dynasty
	var id := str(q["id"])
	var here: String = p.place
	var shut := GameLeague.deal_error(d, id, here)
	if shut != "":   # (nothing can be said to it now: once, not under every button)
		p._reason(shut)
		return
	if p._asking == "break:" + id:
		p._ask(_t("break_ask", {"town": q["name"], "n": _b("broken_years")}), func(): p._asking = ""; p._act(GameLeague.leave(d, id)), "Leave_" + key)
		return
	p._button(_t("envoy", {"gold": _num(GameLeague.envoy_gold(d)), "n": _b("envoy")}), func(): p._act(GameLeague.envoy(d, id, here)), GameLeague.envoy_error(d, id, here), "Envoy_" + key)
	var who := GameLeague.profile(d, id)
	p._button(_t("call", {"title": who["title"], "ruler": who["ruler"], "gold": _num(GameLeague.call_gold(d)), "n": _b("call")}), func(): p._act(GameLeague.call_on(d, id, here)), GameLeague.call_error(d, id, here), "Call_" + key)
	if GameLeague.need_wait(d, q) < 0:
		var n := GameLeague.need_def(d, id)
		var words := ""
		if n.has("material"):
			words = _t("send_goods", {"goods": GameLeague.goods(str(n["material"]), int(n["n"])), "n": _b("need")})
		elif here == id or GameWatch.ride(d, q) <= 0.0:
			words = _t("need_fight", {"town": q["name"], "n": _b("need")})
		else:
			words = _t("need_ride", {"town": q["name"], "n": _b("need"), "time": GameWatch.ride_words(d, q)})
		p._button(words, func(): p._act(GameLeague.meet(d, id, here)), GameLeague.need_error(d, id, here), "Need_" + key)
	if GameLeague.pact(d, id).is_empty():
		return
	var kind := GameLeague.next_kind(q)
	if kind != "":
		p._button(_t(kind), func(): p._act(GameLeague.agree(d, id)), GameLeague.agree_error(d, id), "Agree_" + key)
		var t: Dictionary = GameLeague.data()["trade"]
		p._reason(_t("trade_tip", {"pct": p._pct(float(t["share"])), "gold": _num(GameKingdom._gold(d, float(t["top"])))}) if kind == "trade" else _t("ally_tip", {"n": _num(int(GameLeague.data()["ally"]["every"]))}))
	if GameLeague.trades(q):
		p._button(_t("break", {"town": q["name"]}), func(): p._ask_first("break:" + id), GameLeague.deal_error(d, id), "Leave_" + key)
	else:
		p._button(_t("leave", {"town": q["name"]}), func(): p._act(GameLeague.leave(d, id)), GameLeague.deal_error(d, id), "Leave_" + key)


## The other towns the family knows, nearest first, each with the envoy that would begin it.
static func _others(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	var open: bool = p._deal == OTHERS
	p._button(_t("hide" if open else "others"), func(): _open(p, "" if open else OTHERS, "OtherTowns"), "", "OtherTowns")
	if not open:
		return
	var list := GameLeague.others(d).filter(func(t): return str(t["id"]) != p.place)
	if list.is_empty():
		p._line(_t("others_none"), true)
	for t in list:
		var id := str(t["id"])
		var who := GameLeague.profile(d, id)
		p._line(_t("others_line", {"town": t["name"], "temper": GameLeague.data()["tempers"][who["temper"]]["name"], "n": _num(int(who["start"]))}))
		p._button(_t("envoy_first", {"town": t["name"], "gold": _num(GameLeague.envoy_gold(d))}), func(): p._deal = id; p._focus_next = "Deal_" + p._node(id); p._act(GameLeague.envoy(d, id)), GameLeague.envoy_error(d, id), "First_" + p._node(id))


static func _open(p: Control, what: String, back: String) -> void:
	p._deal = what
	p._asking = ""
	p._focus_next = back
	p._build()


## On the card of a town of the house's: what trade brings it, and the riders of allies while a host gathers against it.
static func row(p: Control, h: Dictionary) -> void:
	var d: GameDynasty = p.dynasty
	if not GameLeague.laws(d) or GameLeague.pacts(d).is_empty():
		return
	var gold := GameLeague.trade_gold(d, h, GameKingdom.own_dues(d, h))
	if gold > 0:
		p._reason(_t("trade_card", {"gold": _num(gold), "towns": _names(GameLeague.partners(d, h))}))
	var id := str(h["id"])
	if not GameWatch.threatened(d, id):
		return
	var come := GameLeague.riders(d, id)
	if not come.is_empty():
		p._line(_t("riders", {"towns": _names(come)}) + ("" if GameLeague.betters(d) else " " + _t("riders_bare")))
	for q in GameLeague.pacts(d):
		if str(q["kind"]) == "ally" and str(q["rides"]) == "":
			var ally := str(q["id"])
			p._button(_t("send_for", {"town": q["name"]}), func(): p._act(GameLeague.send_for(d, ally)), GameLeague.send_error(d, ally), "Riders_" + p._node(ally))
			if GameLeague.send_error(d, ally) == "":
				p._reason(_t("send_for_tip", {"n": _num(int(GameLeague.data()["ally"]["every"]))}) if GameLeague.betters(d) else _t("send_for_bare", {"heir": d.heir.name}))


static func _names(list: Array) -> String:
	return GameMessages.text("life", "list_comma").join(PackedStringArray(list.map(func(q): return str(q["name"]))))
