## The Estate (roadmap items 108-115): family businesses, the family's caravans, servants and staff, gardens and orchards, the vault, the
## will, the market ledger and house decoration. It draws what GameEstate reads and calls its actions; it computes nothing. A button that
## cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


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
	Kit.clear(_body)
	var d := dynasty
	if d.state != "life" or d.heir == null:
		_body.add_child(Kit.button(_t("close"), func(): queue_free(), Vector2(0, 48)))
		return
	var dd := GameEstate.data()
	var sc := GameData.enemy_scale(d.gen)
	# 108 family businesses
	_heading(_t("biz_heading"), _t("panel_tip"))
	var any_biz := false
	for kind in dd["businesses"]["kinds"]:
		var k := str(kind)
		var def: Dictionary = dd["businesses"]["kinds"][k]
		var b := GameEstate.business(d, k)
		if b.is_empty():
			_button(_t("biz_found", {"name": def["name"], "gold": GameText.num(int(round(float(def["found"]) * sc)))}), func(): _act(GameEstate.found(d, k)), GameEstate.found_error(d, k), "Found_" + k)
			continue
		any_biz = true
		_line(_t("biz_line", {"name": def["name"], "town": GameWorld.place(str(b["town"])).get("name", b["town"]), "level": GameText.num(int(b["level"])),
			"max": GameText.num(int(dd["businesses"]["max_level"])), "gold": GameText.num(GameEstate.business_income(d, b)),
			"pct": GameText.num(int(round(float(b["reinvest"]) * 100.0))), "manager": _t("biz_manager") if bool(b["manager"]) else ""}))
		_button(_t("biz_upgrade", {"name": def["name"], "gold": GameText.num(GameEstate.upgrade_cost(d, b))}), func(): _act(GameEstate.upgrade(d, k)), GameEstate.upgrade_error(d, k), "Upgrade_" + k)
		var row := _flow("Reinvest_" + k)
		for sh in dd["businesses"]["reinvest"]:
			var share := float(sh)
			var rb := Kit.button(_t("biz_reinvest", {"pct": GameText.num(int(round(share * 100.0)))}), func(): GameEstate.set_reinvest(d, k, share); _act({"ok": true}), Vector2(0, 44))
			rb.disabled = is_equal_approx(float(b["reinvest"]), share)
			row.add_child(rb)
		var man := bool(b["manager"])
		row.add_child(Kit.button(_t("biz_manager_off") if man else _t("biz_manager_on", {"gold": GameText.num(int(round(float(dd["businesses"]["manager_wage"]) * sc)))}),
			func(): GameEstate.set_manager(d, k, not man); _act({"ok": true}), Vector2(0, 44)))
	if not any_biz:
		_line(_t("biz_none"), true)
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


# ---------------------------------------------------------------- helpers

func _act(res: Dictionary) -> void:
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_build()
	if not bool(res.get("ok", false)) and str(res.get("message", "")) != "":
		_body.add_child(_wrapped(Kit.label(str(res["message"]), 14, Kit.bad())))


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
