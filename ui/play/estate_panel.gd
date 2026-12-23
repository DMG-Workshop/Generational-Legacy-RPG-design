## The Estate (roadmap items 108-115): family businesses, the family's caravans, servants and staff, gardens and orchards, the vault, the
## will, the market ledger and house decoration. It draws what GameEstate reads and calls its actions; it computes nothing. A button that
## cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const DebtRows := preload("res://ui/play/debt_rows.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer
var _managed := ""       # the business whose buttons are shown (uid)
var _selling := false    # it is asked whether to sell it
var _leaving := false    # a thing for the will is being chosen
var _thing := {}         # the thing chosen (a GameEstate.leavable row)
var _child := -1         # the child it would go to
var _focus_next := ""    # the button that has the focus once it is drawn again, when not the one pressed


func _ready() -> void:
	var v := Kit.overlay(self, GameEstate.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "EstateScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameEstate.text(key, vals)


func _build() -> void:
	var was := get_viewport().gui_get_focus_owner() if is_inside_tree() else null   # (kept on the button pressed, for a gamepad or the keyboard)
	if was != null and _body.is_ancestor_of(was):
		_refocus.call_deferred(_focus_next if _focus_next != "" else str(was.name), not was.has_focus(true))
	_focus_next = ""
	Kit.clear(_body)
	var d := dynasty
	if d.state != "life" or d.heir == null:
		_body.add_child(Kit.button(_t("close"), func(): queue_free(), Vector2(0, 48)))
		return
	var dd := GameEstate.data()
	var sc := GameData.enemy_scale(d.gen)
	# 108 family businesses
	_heading(_t("biz_heading"), _t("panel_tip"))
	_businesses()
	# 109 caravans
	_heading(_t("caravan_heading"))
	var cvs: Array = GameEstate.estate(d).get("caravans", [])
	if cvs.is_empty():
		_line(_t("caravan_none"), true)
	for cv in cvs:
		_line(_t("caravan_line", {"gold": GameText.num(int(cv["gold"])), "from": GameWorld.place(str(cv["from"])).get("name", ""), "to": GameWorld.place(str(cv["to"])).get("name", ""),
			"year": GameText.num(int(cv["due"])), "guard": _t("caravan_guarded") if bool(cv["guard"]) else ""}))
		_line(GameTraffic.where_line(d, cvs.find(cv)), true)   # where it is on the road today
	var gold := GameEstate.caravan_gold(d)
	for town in GameTown.towns():
		var to := str(town)
		if to == d.world.location:
			continue
		var tn := str(GameWorld.place(to).get("name", to))
		_line(_t("caravan_risk", {"to": tn, "pct": GameText.num(int(round(GameEstate.caravan_risk(d, to, false) * 100.0)))}), true)
		_button(_t("caravan_send", {"gold": GameText.num(gold), "to": tn}), func(): _act(GameEstate.send_caravan(d, to, false)), GameEstate.caravan_error(d, to, false), "Caravan_" + to)
		_button(_t("caravan_send_guard", {"gold": GameText.num(gold), "to": tn, "fee": GameText.num(GameEstate.guard_fee(gold))}), func(): _act(GameEstate.send_caravan(d, to, true)), GameEstate.caravan_error(d, to, true))
	# 110 staff
	_heading(_t("staff_heading"))
	for role in GameEstate.ROLES:
		var r := str(role)
		var rdef: Dictionary = dd["staff"]["roles"][r]
		var s := GameEstate.servant(d, r)
		if s.is_empty():
			_button(_t("staff_hire", {"role": str(rdef["name"]).to_lower(), "gold": GameText.num(int(round(float(rdef["hire"]) * sc))), "wage": GameText.num(GameEstate.wage(d, r))}),
				func(): _act(GameEstate.hire(d, r)), GameEstate.hire_error(d, r), "Hire_" + r)
			_reason(str(rdef["say"]))
		else:
			_line(_t("staff_line", {"name": s["name"], "trait": dd["staff"]["traits"][str(s["trait"])]["name"], "role": str(rdef["name"]).to_lower(), "say": rdef["say"],
				"loyalty": GameText.num(int(s["loyalty"])), "wage": GameText.num(GameEstate.wage(d, r, str(s["trait"]))), "heirs": GameText.num(int(s["heirs"]))}))
			_button(_t("staff_dismiss", {"role": str(rdef["name"]).to_lower()}), func(): _act(GameEstate.dismiss(d, r)), "")
	# 111 gardens
	_heading(_t("garden_heading"))
	var gardens: Array = GameEstate.estate(d).get("gardens", [])
	if gardens.is_empty():
		_line(_t("garden_none"), true)
	for g in gardens:
		var gdef: Dictionary = dd["gardens"]["kinds"][str(g["kind"])]
		_line(_t("garden_line", {"name": gdef["name"], "grown": GameText.num(int(floor(float(g["grown"])))), "mature": GameText.num(int(gdef["mature"])),
			"ripe": _t("garden_ripe") if float(g["grown"]) >= float(gdef["mature"]) else "", "tend": GameText.num(int(round(float(gdef["tend"]) * sc)))}))
	for kind in dd["gardens"]["kinds"]:
		var gk := str(kind)
		var gd2: Dictionary = dd["gardens"]["kinds"][gk]
		_button(_t("garden_plant", {"name": str(gd2["name"]).to_lower(), "gold": GameText.num(int(round(float(gd2["cost"]) * sc))), "years": GameText.num(int(gd2["mature"]))}),
			func(): _act(GameEstate.plant(d, gk)), GameEstate.plant_error(d, gk), "Plant_" + gk)
	# 112 the vault
	_heading(_t("vault_heading"))
	_line(_t("vault_line", {"gold": GameText.num(GameEstate.vault(d)), "pct": GameText.num(int(round(float(dd["vault"]["interest"]) * 100.0))),
		"tax": GameText.num(int(round(float(dd["vault"]["tax"]) * 100.0))), "carry": GameText.num(int(round(float(GameData.bal("gold_inherit_fraction")) * 100.0)))}))
	var vwhy := GameEstate.vault_error(d)
	var vrow := _flow("Vault")
	for amt in dd["vault"]["amounts"]:
		var a := int(amt)
		var db := Kit.button(_t("vault_deposit", {"gold": GameText.num(a)}), func(): _act(GameEstate.deposit(d, a)), Vector2(0, 44))
		db.disabled = vwhy != "" or d.heir.gold < a
		vrow.add_child(db)
		var wb := Kit.button(_t("vault_withdraw", {"gold": GameText.num(a)}), func(): _act(GameEstate.withdraw(d, a)), Vector2(0, 44))
		wb.disabled = vwhy != "" or GameEstate.vault(d) < a
		vrow.add_child(wb)
	var all := Kit.button(_t("vault_all"), func(): _act(GameEstate.deposit(d, d.heir.gold)), Vector2(0, 44))
	all.name = "DepositAll"
	all.disabled = vwhy != "" or d.heir.gold <= 0
	vrow.add_child(all)
	if vwhy != "":
		_reason(vwhy)
	# 79 the family's debt to the bank (the Bloodline panel's too)
	_heading(_t("bank_heading"))
	DebtRows.add(self, _body, d)
	# 113 the will
	_heading(_t("will_heading"))
	var share := GameEstate.will_share(d)
	if share < 0.0:
		_line(_t("will_none", {"fair": GameText.num(int(round(float(dd["wills"]["fair"]) * 100.0)))}), true)
	else:
		_line(_t("will_line", {"heir": d.heir.name, "pct": GameText.num(int(round(share * 100.0)))}))
	var wrow := _flow("Will")
	for sh in dd["wills"]["shares"]:
		var s2 := float(sh)
		var b2 := Kit.button(_t("will_set", {"pct": GameText.num(int(round(s2 * 100.0)))}), func(): _act(GameEstate.make_will(d, s2)), Vector2(0, 44))
		b2.disabled = is_equal_approx(share, s2)
		wrow.add_child(b2)
	_gifts()
	# 114 the market
	_heading(_t("market_heading"))
	if not GameEstate.market_open(d):
		_line(_t("market_off"), true)
		_button(_t("market_open"), func(): _act(GameEstate.open_market(d)), "", "MarketOpen")
	else:
		for town in GameTown.towns():
			_line(_t("market_line", {"town": GameWorld.place(str(town)).get("name", town), "pct": GameText.num(int(round(GameEstate.market_index(d, str(town)) * 100.0)))}))
		_line(_t("market_goods", {"n": GameText.num(GameEstate.goods(d))}))
		_button(_t("market_buy", {"gold": GameText.num(GameEstate.lot_price(d, false))}), func(): _act(GameEstate.buy_goods(d)), GameEstate.trade_error(d, false), "BuyGoods")
		_button(_t("market_sell", {"gold": GameText.num(GameEstate.lot_price(d, true))}), func(): _act(GameEstate.sell_goods(d)), GameEstate.trade_error(d, true), "SellGoods")
	# 115 decor
	_heading(_t("decor_heading"))
	if GameEstate.decor(d).is_empty():
		_line(_t("decor_none"), true)
	else:
		_line(_t("decor_line", {"comfort": GameText.num(int(GameEstate.comfort(d))), "pct": GameText.num(int(round(GameEstate.prestige(d) * 100.0)))}))
	for id in dd["decor"]["items"]:
		var di := str(id)
		var ddef: Dictionary = dd["decor"]["items"][di]
		_button(_t("decor_buy", {"name": str(ddef["name"]).to_lower(), "gold": GameText.num(int(round(float(ddef["cost"]) * sc)))}), func(): _act(GameEstate.buy_decor(d, di)), GameEstate.decor_error(d, di), "Decor_" + di)
	_body.add_child(Kit.button(_t("close"), func(): queue_free(), Vector2(0, 48)))


func _refocus(node_name: String, hidden: bool) -> void:
	var b: Control = _body.find_child(node_name, true, false) as Control
	if b != null and b.is_inside_tree():
		b.grab_focus(hidden)


# ---------------------------------------------------------------- the family's businesses

## Every business in a row of its own, town by town, each with its buttons behind Manage; then what can be founded where the heir stands.
func _businesses() -> void:
	var d := dynasty
	var bd: Dictionary = GameEstate.data()["businesses"]
	var list := GameEstate.businesses(d)
	if list.is_empty():
		_line(_t("biz_none"), true)
	elif list.size() > 1:
		var sum := 0
		for b in list:
			sum += GameEstate.business_income(d, b)
		_line(_t("biz_sum", {"n": GameText.num(list.size()), "gold": GameText.num(sum)}))
	for town in GameTown.towns():
		for b in list:
			if str(b["town"]) == str(town):
				_business(b, list.size() == 1)
	var here := d.world.location
	for kind in bd["kinds"]:
		var k := str(kind)
		var def: Dictionary = bd["kinds"][k]
		_button(_t("biz_found", {"a_name": GameText.a_an(str(def["name"])), "gold": GameText.num(int(round(float(def["found"]) * GameData.enemy_scale(d.gen))))}), func(): _act(GameEstate.found(d, k)), GameEstate.found_error(d, k), "Found_" + k)
		var there := GameEstate.count_in(d, k, here)
		if there > 0 and there < (bd["crowd"] as Array).size():
			_reason(_t("biz_found_more", {"town": GameWorld.place(here).get("name", here), "n": GameText.num(there), "name": str(def["name"]).to_lower(), "pct": _pct(GameEstate.crowd_share(there))}))


func _business(b: Dictionary, alone: bool) -> void:
	var d := dynasty
	var bd: Dictionary = GameEstate.data()["businesses"]
	var id := GameEstate.uid(b)
	var name := GameEstate.business_name(d, b, true)
	var watched := GameEstate.watched(d, b)
	var place := GameEstate.place_mult(d, b) / (1.0 if watched else float(bd["unwatched"]))
	var words := _t("biz_line", {"name": name, "level": GameText.num(int(b["level"])),
		"max": GameText.num(int(bd["max_level"])), "gold": GameText.num(GameEstate.business_income(d, b)), "crowd": _t("biz_crowd", {"pct": _pct(place)}) if place < 0.999 else "",
		"watched": "" if watched else _t("biz_unwatched", {"pct": _pct(float(bd["unwatched"]))}),
		"pct": _pct(float(b["reinvest"])), "manager": _t("biz_manager") if bool(b["manager"]) else ""})
	var open := alone or _managed == id
	if alone:
		_line(words)
	else:
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		_body.add_child(head)
		var l := _wrapped(Kit.label(words, 15))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(l)
		var mb := Kit.button(_t("biz_hide") if open else _t("biz_manage"), func(): _manage("" if open else id), Vector2(120, 44))
		mb.name = "Manage_" + id
		mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(mb)
	if not open:
		return
	if _selling and _managed == id:
		_line(_t("biz_sell_ask", {"name": name, "gold": GameText.num(GameEstate.sale_price(b))}))
		var ask := _flow("SellAsk")
		var yes := Kit.button(_t("biz_sell_yes"), func(): _sell(id), Vector2(120, 44))
		yes.name = "SellYes"
		ask.add_child(yes)
		var stay := Kit.button(_t("will_no"), func(): _manage(id), Vector2(120, 44))
		stay.name = "SellNo"
		ask.add_child(stay)
		return
	_button(_t("biz_upgrade", {"gold": GameText.num(GameEstate.upgrade_cost(d, b))}), func(): _act(GameEstate.upgrade(d, id)), GameEstate.upgrade_error(d, id), "Upgrade_" + id)
	var row := _flow("Reinvest_" + id)
	for sh in bd["reinvest"]:
		var share := float(sh)
		var rb := Kit.button(_t("biz_reinvest", {"pct": _pct(share)}), func(): GameEstate.set_reinvest(d, id, share); _act({"ok": true}), Vector2(0, 44))
		rb.disabled = is_equal_approx(float(b["reinvest"]), share)
		row.add_child(rb)
	var man := bool(b["manager"])
	row.add_child(Kit.button(_t("biz_manager_off") if man else _t("biz_manager_on", {"gold": GameText.num(int(round(float(bd["manager_wage"]) * GameData.enemy_scale(d.gen))))}),
		func(): GameEstate.set_manager(d, id, not man); _act({"ok": true}), Vector2(0, 44)))
	var sell := Kit.button(_t("biz_sell", {"gold": GameText.num(GameEstate.sale_price(b))}), func(): _manage(id, true), Vector2(0, 44))
	sell.name = "Sell_" + id
	row.add_child(sell)


func _manage(id: String, sell: bool = false) -> void:
	_focus_next = "SellNo" if sell else "Manage_" + (id if id != "" else _managed)
	_managed = id
	_selling = sell
	_build()


func _sell(id: String) -> void:
	_managed = ""
	_selling = false
	_act(GameEstate.sell_business(dynasty, id))


# ---------------------------------------------------------------- what the will leaves by name

## The gifts written, each with its way back; then, a step at a time, a thing, a child, and what it means before it is written.
func _gifts() -> void:
	var d := dynasty
	var given := GameEstate.gifts(d)
	_line(_t("will_things" if not given.is_empty() else "will_things_none"), given.is_empty())
	for g in given:
		var what := str(g["what"])
		var id := str(g["id"])
		_line(_t("will_gift", {"thing": g["name"], "name": g["child"]}))
		_button(_t("will_strike", {"thing": g["name"]}), func(): _act(GameEstate.take_back(d, what, id)), "")
	if GameDebts.behind(d):
		var l := _wrapped(Kit.label(_t("will_behind"), 15, Kit.bad()))
		l.name = "WillBehind"
		_body.add_child(l)
	var kids := GameEstate.will_children(d)
	if not _leaving:
		_button(_t("will_add"), func(): _leave_step(true), _t("will_no_children") if kids.is_empty() else "", "WillAdd")
		_reason(_t("will_feel"))
		_reason(_t("will_home"))
		return
	if _thing.is_empty():
		_line(_t("will_pick", {"heir": d.heir.name}))
		var things := GameEstate.leavable(d)
		for sort in GameEstate.GIFTS:
			var some: Array = things.filter(func(t): return t["what"] == sort)
			if some.is_empty():
				continue
			_reason(_t("gift_heading_" + str(sort)))
			var row := _flow("Leave_" + str(sort))
			for t in some:
				var thing: Dictionary = t
				row.add_child(Kit.button(_t("will_pick_one", {"name": t["name"], "gold": GameText.num(int(t["value"]))}) if sort != "heirloom" else str(t["name"]), func(): _leave_step(true, thing), Vector2(0, 44)))
	elif _child < 0:
		_line(_t("will_to", {"thing": _thing["name"]}))
		var row := _flow("LeaveTo")
		for c in kids:
			var kid: GameHeir = c
			row.add_child(Kit.button(kid.name, func(): _leave_step(true, _thing, kid.id), Vector2(120, 44)))
	else:
		var who: Array = kids.filter(func(c): return c.id == _child)
		if not who.is_empty():
			_line(_t("will_ask", {"thing": _thing["name"], "name": who[0].name, "heir": d.heir.name}))
			var yes := Kit.button(_t("will_yes"), _write_gift, Vector2(0, 44))
			yes.name = "WillYes"
			_body.add_child(yes)
	var no := Kit.button(_t("will_no"), func(): _leave_step(false), Vector2(0, 44))
	no.name = "WillNo"
	_body.add_child(no)


func _leave_step(on: bool, thing: Dictionary = {}, child: int = -1) -> void:
	_focus_next = "WillNo" if on else "WillAdd"
	_leaving = on
	_thing = thing
	_child = child
	_build()


func _write_gift() -> void:
	var t := _thing
	var c := _child
	_leaving = false
	_thing = {}
	_child = -1
	_focus_next = "WillAdd"
	_act(GameEstate.give(dynasty, str(t["what"]), str(t["id"]), c))


# ---------------------------------------------------------------- helpers

func _act(res: Dictionary) -> void:
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_build()
	if not bool(res.get("ok", false)) and str(res.get("message", "")) != "":
		_body.add_child(_wrapped(Kit.label(str(res["message"]), 14, Kit.bad())))


static func _pct(f: float) -> String:
	return GameText.num(int(round(f * 100.0)))


func _button(t: String, f: Callable, why: String, node_name: String = "") -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	if node_name != "":
		b.name = node_name
	b.disabled = why != ""
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(b)
	if why != "":
		_reason(why)


func _heading(t: String, tip: String = "") -> void:
	var l := Kit.label(t, 18, Kit.ACCENT)
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(l)


func _line(t: String, dim: bool = false) -> void:
	_body.add_child(_wrapped(Kit.label(t, 15, Kit.dim() if dim else Kit.TEXT)))


func _reason(t: String) -> void:
	_body.add_child(_wrapped(Kit.label(t, 13, Kit.dim())))


func _flow(node_name: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = node_name
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	_body.add_child(f)
	return f


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
