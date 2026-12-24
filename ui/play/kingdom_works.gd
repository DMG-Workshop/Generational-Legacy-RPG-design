## The market and the works on a town's card in the Kingdom panel (GameWorks): what stands, what is being built, who asks for a place, and,
## behind Manage, the buttons to grant, to build and to stop. It draws what GameWorks reads and calls its actions; it computes nothing. An
## occupied town has none of it.
extends RefCounted


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameWorks.text(key, vals)


static func _n(v: Variant) -> String:
	return GameText.num(int(v))


static func row(p: Control, h: Dictionary) -> void:
	var d: GameDynasty = p.dynasty
	if GameWatch.occupied(h):
		return
	var id := str(h["id"])
	var y := GameKingdom._year(d)
	var w := GameWorks.of(h)
	if GameWorks.market(h):
		var gold := _n(GameWorks.market_gold(d, h))
		if GameWorks.keeps_days(h):
			p._line(_t("market_day", {"town": h["name"], "gold": gold, "every": _n(GameTownLife.setting("market_every")), "day": _n(GameTownLife.next_market_day(d, id))}))
		else:
			p._line(_t("market_on", {"town": h["name"], "gold": gold}))
	var shops := GameWorks.shops(h)
	if not shops.is_empty():
		p._line(_t("shops_on", {"list": ", ".join(shops.map(func(s): return GameWorks.shop_name(s[0]) + (" (%s)" % _t("building") if int(s[1]) > y else "")))}))
	if not (w["list"] as Array).is_empty():
		p._line(_t("works_on", {"list": ", ".join((w["list"] as Array).map(func(e): return str(GameWorks.def(str(e))["name"]).to_lower()))}))
	if not (w["doing"] as Dictionary).is_empty():
		p._line(_t("doing", {"work": GameWorks.def(str(w["doing"]["id"]))["name"], "year": _n(w["doing"]["year"])}))
	if p._open == id:
		_orders(p, h, p._node(id))


static func _orders(p: Control, h: Dictionary, key: String) -> void:
	var d: GameDynasty = p.dynasty
	var id := str(h["id"])
	p._heading(_t("heading"), _t("tip"))
	if h.has("site") and not GameSettle.hall_done(h, GameKingdom._year(d)):
		p._reason(GameSettle.text("home_hall"))
		return
	var m: Dictionary = GameWorks.data()["market"]
	if not GameWorks.market(h):
		if int(h["homes"]) < int(m["homes"]):
			p._reason(_t("market_wait", {"n": _n(m["homes"])}))
		else:
			p._line(_t("market_ask", {"town": h["name"]}))
			_button(p, h, _t("market", {"cost": GameWorks.cost_text(d, m)}), func(): p._act(GameWorks.grant_market(d, id)), GameWorks.market_error(d, id), "Market_" + key, m)
	var ask := GameWorks.next_ask(d, h)
	if not ask.is_empty():
		var sid := str(ask["id"])
		var who := _t("who_" + sid)
		if int(h["homes"]) < int(ask["homes"]):
			p._reason(_t("shop_wait", {"who": who, "n": _n(ask["homes"])}))
		else:
			var c: Dictionary = GameWorks.data()["shops"]
			p._line(_t("shop_ask", {"who": who, "town": h["name"]}))
			_button(p, h, _t("shop", {"who": GameWorks._lower(who), "cost": GameWorks.cost_text(d, c)}), func(): p._act(GameWorks.build_shop(d, id, sid)), GameWorks.shop_error(d, id, sid), "Shop_" + key, c)
	var doing: Dictionary = GameWorks.of(h)["doing"]
	if not doing.is_empty():
		var name := str(GameWorks.def(str(doing["id"]))["name"]).to_lower()
		if p._asking == "stop:" + id:
			p._ask(_t("stop_ask", {"work": name, "town": h["name"]}), func(): p._asking = ""; p._act(GameWorks.stop(d, id)), "Stop_" + key)
		else:
			p._button(_t("stop"), func(): p._ask_first("stop:" + id), GameWorks._shut(d, id), "Stop_" + key)
		return
	for w in GameWorks.works_for(h):
		var wid := str(w["id"])
		if GameWorks.has(h, wid):
			continue
		_button(p, h, _t("work", {"work": w["name"], "cost": GameWorks.cost_text(d, w)}), func(): p._act(GameWorks.start(d, id, wid)), GameWorks.work_error(d, id, wid), "Work_%s_%s" % [wid, key], w)
		p._reason(GameWorks.does(h, wid))


## A button that costs something, and under it who pays the gold, or why it cannot be pressed.
static func _button(p: Control, h: Dictionary, words: String, f: Callable, why: String, node_name: String, cost: Dictionary) -> void:
	p._button(words, f, why, node_name)
	if why == "":
		p._reason(_t("chest_pays" if GameWorks.chest_pays(p.dynasty, h, cost) else "purse_pays", {"heir": p.dynasty.heir.name}))
