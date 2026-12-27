## The Kingdom panel (GameKingdom, stage 1: the Charter): the town the heir stands in and how it regards the house, the towns the house
## holds (a card each, its buttons behind Manage), and the towns being courted. It draws what GameKingdom reads and calls its actions; it
## computes nothing. A button that cannot be used now is disabled, with its reason as text under it.
## `place` is the id of the town the heir stands in ("" in none), given by whoever opens the panel: the open world knows it, and in the text
## game it is GameKingdom.place_in. A later stage adds a section to each card with a `row(panel, holding)` of its own (GameKingdom.PARTS); a
## settlement's is settle_rows.gd's, and so is the section for a ruin that could be raised (`site`).
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const SettlePanel := preload("res://ui/play/settle_rows.gd")
const Watch := preload("res://ui/play/kingdom_watch.gd")
const Works := preload("res://ui/play/kingdom_works.gd")
const League := preload("res://ui/play/kingdom_league.gd")
const Crown := preload("res://ui/play/kingdom_crown.gd")
const SECTIONS: Array = [Crown, Watch, Works, League]   # the later stages' parts of a town's card (`row(panel, holding)`), beside any of GameKingdom.PARTS

var dynasty: GameDynasty
var on_change: Callable
var place := "?"        # "?": nobody said, so the text game's own
var site := ""           # the ruin the heir stands by, when a town could be raised there (its landmark id: settle_rows.gd)
var settle := {}        # what is being decided about it
var sandbox: GameSandbox   # the open world the panel is over, null in the text game
var crown := {}         # the crown being planned: {name, capital, law} (kingdom_crown.gd)
var _body: VBoxContainer
var _open := ""         # the holding whose buttons are shown
var _deal := ""         # the town of the league whose buttons are shown (kingdom_league.gd), or what of the crown's is open: "crown", "law", "post:<id>"
var _asking := ""       # what is asked before it is done: "charter", "drop:<id>", "give_up:<id>", "break:<id>", "raise_crown", "law:<id>" or "lay"
var _focus_next := ""   # the button that has the focus once it is drawn again, when not the one pressed


func _ready() -> void:
	if place == "?":
		place = GameKingdom.place_in(dynasty)
	var v := Kit.overlay(self, _t("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "KingdomScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	if not GameKingdom.holds(dynasty, place) and GameKingdom.holdings(dynasty).size() == 1:
		_open = str(GameKingdom.holdings(dynasty)[0]["id"])
	elif GameKingdom.holds(dynasty, place):
		_open = place
	if site != "" and GameKingdom.holds(dynasty, GameSettle.id_of(GameWildsSites.get_landmark(dynasty, site))):   # (the old stones of a place already raised)
		_open = GameSettle.id_of(GameWildsSites.get_landmark(dynasty, site))
		site = ""
	_build()


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameKingdom.text(key, vals)


static func _node(id: String) -> String:
	return GameFarTravel.node_id(id)


func _build() -> void:
	var was := get_viewport().gui_get_focus_owner() if is_inside_tree() else null   # (kept on the button pressed, for a gamepad or the keyboard)
	if was != null and _body.is_ancestor_of(was):
		_refocus.call_deferred(_focus_next if _focus_next != "" else str(was.name), not was.has_focus(true))
	_focus_next = ""
	Kit.clear(_body)
	var d := dynasty
	if d.state == "life" and d.heir != null:
		if site != "" and not GameKingdom.holds(d, place):
			SettlePanel.offer(self)
		elif not GameKingdom.holds(d, place):
			_here()
		if GameCrown.crowned(d):   # (the realm over its towns; a crown to raise under them)
			Crown.section(self)
			_held()
		else:
			_held()
			Crown.section(self)
		League.section(self)
		_courted()
	var close := Kit.button(_t("close"), func(): queue_free(), Vector2(0, 48))
	close.name = "CloseKingdom"
	_body.add_child(close)


func _refocus(node_name: String, hidden: bool) -> void:
	var b: Control = _body.find_child(node_name, true, false) as Control
	if b == null or not b.is_inside_tree() or (b is Button and (b as Button).disabled):   # (what was pressed is gone or shut: the way out keeps the focus)
		b = _body.find_child("CloseKingdom", true, false) as Control
	if b != null and b.is_inside_tree():
		b.grab_focus(hidden)


# ---------------------------------------------------------------- the town the heir stands in, not the house's

## One story of it: how it regards the house, what that is made of (gifts, services, the gold that made it grow, an office held, the goal
## of ruling it), who keeps it, which side the war left it to, which rival wants it; then what the heir can do about it.
func _here() -> void:
	var d := dynasty
	_heading(_t("here_heading", {"heir": d.heir.name}), _t("panel_tip"))
	var t := GameKingdom.town(d, place) if place != "" else {}
	if t.is_empty():
		_line(_t("here_none", {"heir": d.heir.name}), true)
		return
	var id := place
	if id in GameKingdom.data()["not_for_sale"]:
		_line(_t("not_sold", {"town": t["name"]}), true)
		return
	var kind := _t("city_kind" if bool(t["city"]) else "town_kind", {"homes": GameText.num(GameKingdom.homes_of(t))})
	_line(_t("regard_line", {"town": t["name"], "kind": kind, "n": GameText.num(GameKingdom.regard(d, id)), "need": GameText.num(GameKingdom.regard_need(d, id))}))
	var bar := Kit.bar(Kit.ACCENT, 100.0, float(GameKingdom.regard(d, id)), Vector2(0, 16))
	bar.name = "RegardBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(bar)
	var parts := GameKingdom.regard_parts(d, id)
	for p in parts:
		_reason(_t("from_" + str(p[0]), {"n": GameText.num(int(p[1])), "max": GameText.num(int(GameKingdom.data()["regard"]["gift_max"])), "heir": d.heir.name}))
	if parts.is_empty():
		_reason(_t("from_none"))
	_memory(id)
	var keeper := GameKingdom.keeper(id)
	if keeper != "":
		_line(_t("keeper_line", {"faction": GameKingdom.sentence(GameFactions.name_of(keeper)), "rank": GameKingdom.rank_name(GameFactions.rank(d, keeper)), "need": GameKingdom.rank_name(str(GameKingdom.data()["charter"]["rank"]))}), true)
	var side := GameSaga.held_by(d, id)
	if side != "":
		_line(_t("war_line", {"side": side}), true)
	var rival := GameKingdom.rival_of(d, id)
	if rival != "":
		_line(_t("need_rival", {"rival": GameRivals.house_name(d, rival), "n": GameText.num(-int(GameKingdom.data()["charter"]["rival_feeling"]))}))
	var rd: Dictionary = GameKingdom.data()["regard"]
	_button(_t("give", {"gold": GameText.num(GameKingdom.gift_gold(d)), "n": GameText.num(int(rd["gift_points"]))}), func(): _act(GameKingdom.give(d, id)), GameKingdom.gift_error(d, id), "Give")
	_button(_t("serve", {"n": GameText.num(int(rd["service_points"]))}), func(): _act(GameKingdom.serve(d, id)), GameKingdom.service_error(d, id), "Serve")
	var cost := GameText.num(GameKingdom.price(d, id))
	if _asking == "charter":
		_ask(_t("charter_ask", {"town": t["name"], "gold": cost, "pct": _pct(float(GameKingdom.data()["charter"]["refund"]))}), func(): _buy(id), "Charter")
	else:
		_button(_t("charter", {"gold": cost}), func(): _ask_first("charter"), GameKingdom.charter_error(d, id), "Charter")


func _buy(id: String) -> void:
	_asking = ""
	_open = id
	_focus_next = "Manage_" + _node(id)
	_act(GameKingdom.buy(dynasty, id))


# ---------------------------------------------------------------- the house's towns

## What the people of a town remember of the family's deeds (GameTownMemory): nothing where there is none.
func _memory(id: String) -> void:
	for m in GameTownMemory.town_lines(dynasty, id):
		var l := _wrapped(Kit.label(str(m["text"]), 15, [Kit.bad(), Kit.TEXT, Kit.good()][int(m["tone"]) + 1]))
		l.name = "Memory"
		_body.add_child(l)


func _held() -> void:
	var d := dynasty
	var list := GameKingdom.holdings(d)
	_heading(_t("held_heading", {"n": GameText.num(list.size()), "max": GameText.num(int(GameKingdom.data()["limits"]["holdings"]))}), _t("panel_tip"))
	if list.is_empty():
		_line(_t("held_none"), true)
		return
	if GameKingdom.young_error(d) != "":
		_line(GameKingdom.young_error(d))
	_reason(_t("watched_line", {"heir": d.heir.name, "n": GameText.num(GameKingdom.watches(d)), "pct": _pct(float(GameKingdom.data()["watch"]["pay"]))}))
	Watch.laws(self)
	for h in list:
		_card(h)


func _card(h: Dictionary) -> void:
	var d := dynasty
	var id := str(h["id"])
	var key := _node(id)
	var open := _open == id
	var head := HBoxContainer.new()
	head.name = "Card_" + key
	head.add_theme_constant_override("separation", 8)
	_body.add_child(head)
	var l := _wrapped(Kit.label(SettlePanel.title(d, h) if h.has("site") else _t("card_line", {"town": h["name"], "homes": GameText.num(int(h["homes"])), "year": GameText.num(int(h["since"]))}), 16))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	if GameWatch.occupied(h):   # (held against the house: there is nothing to manage but winning it back)
		Watch.row(self, h)
		return
	if GameCrown.is_back(d, id):   # (held back by one of the family: the same)
		Crown.back_row(self, h)
		return
	var mb := Kit.button(_t("hide" if open else "manage"), func(): _manage("" if open else id), Vector2(120, 44))
	mb.name = "Manage_" + key
	mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(mb)
	var left := GameKingdom.dues(d, h) - GameKingdom.reeve_of(d, h)
	_line(_t("card_order", {"n": GameText.num(int(h["order"])), "word": GameKingdom.order_word(int(h["order"])), "next": GameText.num(GameKingdom.order_after(d, h))}))
	_line(SettlePanel.money(d, h) if GameSettle.no_reeve(h) else _t("card_money", {"gross": GameText.num(GameKingdom.dues(d, h)), "reeve": GameText.num(GameKingdom.reeve(d)), "heir": d.heir.name,
		"share": _t("share_none") if GameCrown.share_of(d, h) == 0 or left <= 0 else _t("share_some", {"pct": GameText.num(GameCrown.share_of(d, h))})}))
	_line(_t("card_chest", {"gold": GameText.num(int(h["chest"])), "town": h["name"]}))
	if not GameKingdom.watched(d, h):
		_reason(_t("card_unwatched", {"heir": d.heir.name, "pct": _pct(float(GameKingdom.data()["watch"]["pay"])), "n": GameText.num(-int(GameKingdom.data()["watch"]["order"]))}))
	var warn := GameKingdom.warning(h)
	if warn != "":
		var w := _wrapped(Kit.label(warn, 15, Kit.bad()))
		w.name = "Warning_" + key
		_body.add_child(w)
	if open:
		_memory(id)
	SettlePanel.row(self, h)   # (a settlement's homes and people: nothing for a chartered town)
	for p in GameKingdom.PARTS + SECTIONS:   # the later stages' sections
		if (p as Script).get_script_method_list().any(func(m): return str(m["name"]) == "row"):
			p.row(self, h)
	if open:
		_buttons(h, key)


func _buttons(h: Dictionary, key: String) -> void:
	var d := dynasty
	var id := str(h["id"])
	if _asking == "give_up:" + id:
		_ask(GameKingdom.worded(h, "give_up_ask", {"town": h["name"], "gold": GameText.num(GameKingdom.refund(h)), "paid": GameText.num(int(h["paid"]))}), func(): _asking = ""; _act(GameKingdom.give_up(d, id)), "GiveUp_" + key)
		return
	SettlePanel.orders(self, h, key)
	_reason(_t("tax_row"))
	var taxes := _flow("Tax_" + key)
	for t in GameKingdom.data()["tax"]:
		var tid := str(t["id"])
		_choice(taxes, _t("tax_set", {"name": t["name"]}), "Tax_%s_%s" % [tid, key], str(h["tax"]) == tid, func(): _act(GameKingdom.set_tax(d, id, tid)))
	_reason(_t("share_row"))
	var shares := _flow("Share_" + key)
	for s in GameKingdom.data()["shares"]:
		var pct := int(s)
		if pct <= GameCrown.share_top(d):
			_choice(shares, _t("share_set", {"pct": GameText.num(pct)}), "Share_%d_%s" % [pct, key], GameCrown.share_of(d, h) == pct, func(): _act(GameKingdom.set_share(d, id, pct)))
	if GameCrown.share_top(d) < 50:
		_reason(GameCrown.text("law_share", {"law": GameCrown.law(d)["name"], "pct": GameText.num(GameCrown.share_top(d))}))
	_button(_t("feast", {"gold": GameText.num(GameKingdom.feast_gold(d)), "n": GameText.num(int(GameKingdom.data()["order"]["feast"]))}), func(): _act(GameKingdom.feast(d, id)), GameKingdom.feast_error(d, id), "Feast_" + key)
	if GameKingdom.feast_error(d, id) == "":
		_reason(_t("feast_chest" if GameKingdom.chest_pays(d, h) else "feast_purse", {"heir": d.heir.name}))
	_button(_t("put", {"gold": GameText.num(GameKingdom.chest_gold(d))}), func(): _act(GameKingdom.put_in(d, id)), GameKingdom.put_error(d, id), "Put_" + key)
	_reason(_t("put_tip"))
	_button(GameKingdom.worded(h, "give_up", {}), func(): _ask_first("give_up:" + id), GameKingdom.shut_error(d, h), "GiveUp_" + key)


func _manage(id: String) -> void:
	_focus_next = "Manage_" + _node(id if id != "" else _open)
	_open = id
	_asking = ""
	_build()


# ---------------------------------------------------------------- the towns being courted

func _courted() -> void:
	var d := dynasty
	var list := GameKingdom.courted(d)
	if list.is_empty():
		return
	_heading(_t("courted_heading", {"n": GameText.num(list.size()), "max": GameText.num(int(GameKingdom.data()["limits"]["courted"]))}))
	for r in list:
		var id := str(r["id"])
		var key := _node(id)
		var t := GameKingdom.town(d, id)
		_line(_t("regard_line", {"town": t["name"], "kind": _t("city_kind" if bool(t["city"]) else "town_kind", {"homes": GameText.num(GameKingdom.homes_of(t))}),
			"n": GameText.num(GameKingdom.regard(d, id)), "need": GameText.num(GameKingdom.regard_need(d, id))}))
		if _asking == "drop:" + id:
			_ask(_t("drop_ask", {"town": t["name"]}), func(): _asking = ""; _act(GameKingdom.drop(d, id)), "Drop_" + key)
		else:
			_button(_t("drop", {"town": t["name"]}), func(): _ask_first("drop:" + id), "", "Drop_" + key)


# ---------------------------------------------------------------- helpers

func _ask_first(what: String) -> void:
	_asking = what
	_focus_next = "AskNo"
	_build()


## The question before something that cannot be undone, with the safe answer focused. `back` is the button it came from.
func _ask(words: String, yes: Callable, back: String) -> void:
	_line(words)
	var row := _flow("Ask")
	var y := Kit.button(_t("yes"), yes, Vector2(120, 44))
	y.name = "AskYes"
	row.add_child(y)
	var n := Kit.button(_t("no"), func(): _asking = ""; _focus_next = back; _build(), Vector2(120, 44))
	n.name = "AskNo"
	row.add_child(n)


func _act(res: Dictionary) -> void:
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if dynasty.battle != null:   # a service: the fight has the screen now
		queue_free()
		return
	_build()
	if not bool(res.get("ok", false)) and str(res.get("message", "")) != "":
		_body.add_child(_wrapped(Kit.label(str(res["message"]), 14, Kit.bad())))


static func _pct(f: float) -> String:
	return GameText.num(int(round(f * 100.0)))


## One of a row of choices: the one in force is shut, as what it is.
func _choice(row: Control, t: String, node_name: String, on: bool, f: Callable) -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	b.name = node_name
	b.disabled = on or GameKingdom.young_error(dynasty) != ""
	row.add_child(b)


func _button(t: String, f: Callable, why: String, node_name: String) -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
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
