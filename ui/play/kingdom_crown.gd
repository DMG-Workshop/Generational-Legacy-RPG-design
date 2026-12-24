## The crown's part of the Kingdom panel (GameCrown): over the towns, the realm of a crowned house (its name, capital, law and oaths) or what
## a crown asks for and the plan of one; on a town's card, the relative who governs it, or the one who holds it back and the three ways to
## mend it. It draws what GameCrown reads and calls its actions. Nothing here for a house on older laws or with no town.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const Scene := preload("res://ui/play/coronation_scene.gd")


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameCrown.text(key, vals)


static func _num(n: int) -> String:
	return GameText.num(n)


static func _bad(p: Control, words: String, node_name: String) -> void:
	var l: Label = p._wrapped(Kit.label(words, 15, Kit.bad()))
	l.name = node_name
	p._body.add_child(l)


static func section(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	if not GameCrown.laws(d) or GameKingdom.holdings(d).is_empty():
		return
	if GameCrown.crowned(d):
		_realm(p)
	else:
		_offer(p)


# ---------------------------------------------------------------- the realm

static func _realm(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	var id := str(GameCrown.law(d)["id"])
	p._heading(GameCrown.name_of(d), _t("tip"))
	p._line(_t("line", {"name": GameCrown.name_of(d), "year": _num(int(d.kingdom["crown"]["since"])), "capital": GameCrown.town_name(d, GameCrown.capital(d))}))
	if not GameCrown.back(d).is_empty():
		_bad(p, _back_words(d), "RealmBack")
	p._line(_t("law_line", {"law": GameCrown.law(d)["name"], "about": GameCrown.law_about(id)}))
	var other: Array = GameCrown.data()["laws"].filter(func(l): return str(l["id"]) != id)
	var wait := GameCrown.law_error(d, str(other[0]["id"])) if not other.is_empty() else ""
	if wait != "":
		p._reason(wait)
	else:
		var open: bool = p._deal == "law"
		p._button(_t("law_hide" if open else "law_change"), func(): _show(p, "" if open else "law", "LawChange"), "", "LawChange")
		if open:
			for l in other:
				var lid := str(l["id"])
				p._reason(GameCrown.law_about(lid))
				if p._asking == "law:" + lid:
					p._ask(_t("law_ask", {"name": GameCrown.name_of(d), "law": l["name"]}), func(): p._asking = ""; p._deal = ""; p._act(GameCrown.set_law(d, lid)), "Law_" + lid)
				else:
					p._button(_t("law_set", {"law": l["name"]}), func(): p._ask_first("law:" + lid), "", "Law_" + lid)
	_oaths(p)
	if p._asking == "lay":
		p._ask(_t("lay_ask"), func(): p._asking = ""; p._act(GameCrown.lay_down(d)), "LayDown")
	else:
		p._button(_t("lay"), func(): p._ask_first("lay"), GameCrown.lay_error(d), "LayDown")


static func _oaths(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	var f: Dictionary = GameCrown.data()["fealty"]
	var oaths := GameCrown.sworn(d)
	p._line(_t("sworn_heading", {"n": _num(oaths.size()), "max": _num(int(f["max"]))}))
	for id in oaths:
		p._reason(_t("sworn_line", {"town": GameCrown.town_name(d, str(id)), "gold": _num(GameCrown.oath_gold(d))}))
	var some := false
	for q in GameLeague.pacts(d):
		var id := str(q["id"])
		var n := GameCrown.near(d, id)
		if str(q["kind"]) != "ally" or id in oaths or n == 0:
			continue
		some = true
		if not GameCrown.rank_met(d, id):
			p._reason(GameCrown.rank_words(d, id))
		if n < int(f["years"]):
			p._reason(_t("near", {"town": q["name"], "n": _num(n), "max": _num(int(f["years"])), "bond": _num(int(f["bond"]))}))
		else:
			p._line(_t("near_ready", {"town": q["name"]}))
			p._button(_t("swear", {"town": q["name"]}), func(): p._act(GameCrown.swear(d, id)), GameCrown.swear_error(d, id), "Swear_" + p._node(id))
	if not some and oaths.size() < int(f["max"]):
		p._reason(_t("near_hint", {"bond": _num(int(f["bond"])), "years": _num(int(f["years"]))}))


# ---------------------------------------------------------------- a crown to raise

static func _offer(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	p._heading(_t("heading"), _t("tip"))
	p._line(_t("offer"))
	for n in GameCrown.needs(d):
		p._reason(_t("met" if bool(n["ok"]) else "unmet", {"what": n["what"]}))
	var why := GameCrown.raise_error(d)
	var open: bool = p._deal == "crown" and why == ""
	if why == "":
		p._line(_t("ready"))
	p._button(_t("plan_hide" if open else "plan"), func(): _plan(p, not open), why, "CrownPlan")
	if not open:
		return
	p._line(_t("name_label"))
	var e := LineEdit.new()
	e.name = "RealmName"
	e.text = str(p.crown["name"])
	e.max_length = int(GameKingdom.data()["limits"]["name"])
	e.tooltip_text = _t("name_tip")
	e.custom_minimum_size = Vector2(260, 44)
	e.text_changed.connect(func(t: String): p.crown["name"] = t)
	p._body.add_child(e)
	p._line(_t("capital_label"))
	var row: HFlowContainer = p._flow("Capitals")
	for h in GameCrown.capitals(d):
		var id := str(h["id"])
		p._choice(row, str(h["name"]), "Capital_" + p._node(id), str(p.crown["capital"]) == id, func(): _pick(p, "capital", id))
	p._line(_t("law_label"))
	var laws: HFlowContainer = p._flow("Laws")
	for l in GameCrown.data()["laws"]:
		var lid := str(l["id"])
		p._choice(laws, str(l["name"]), "First_" + lid, str(p.crown["law"]) == lid, func(): _pick(p, "law", lid))
	p._reason(GameCrown.law_about(str(p.crown["law"])))
	var vals := {"gold": _num(GameCrown.gold(d)), "name": GameSettle.clean_name(str(p.crown["name"])), "capital": GameCrown.town_name(d, str(p.crown["capital"])), "law": GameCrown.law_def(str(p.crown["law"]))["name"]}
	if p._asking == "raise_crown":
		p._ask(_t("raise_ask", vals), func(): _raise(p), "RaiseCrown")
	else:
		p._button(_t("raise", vals), func(): _ask_raise(p), "", "RaiseCrown")


static func _plan(p: Control, open: bool) -> void:
	var d: GameDynasty = p.dynasty
	if open and p.crown.is_empty():
		p.crown = {"name": GameCrown.default_name(d), "capital": str(GameCrown.capitals(d)[0]["id"]), "law": str(GameCrown.data()["laws"][0]["id"])}
	_show(p, "crown" if open else "", "CrownPlan")


static func _pick(p: Control, what: String, id: String) -> void:
	p.crown[what] = id
	p._asking = ""
	p._focus_next = "RaiseCrown"
	p._build()


static func _ask_raise(p: Control) -> void:
	if GameSettle.clean_name(str(p.crown["name"])) == "":
		p._act({"ok": false, "message": _t("name_short")})
		return
	p._ask_first("raise_crown")


static func _raise(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	var res := GameCrown.raise(d, str(p.crown["name"]), str(p.crown["capital"]), str(p.crown["law"]))
	p._asking = ""
	p._deal = ""
	p.crown = {}
	p._act(res)
	if bool(res["ok"]) and p.is_inside_tree():   # the coronation, over the panel
		var scene: Control = Scene.new()
		scene.dynasty = d
		p.add_child(scene)


static func _show(p: Control, what: String, back: String) -> void:
	p._deal = what
	p._asking = ""
	p._focus_next = back
	p._build()


# ---------------------------------------------------------------- a town's card

## Who governs a town of a crowned house, and the relatives who could; what sworn towns bring to the capital.
static func row(p: Control, h: Dictionary) -> void:
	var d: GameDynasty = p.dynasty
	if not GameCrown.crowned(d):
		return
	var id := str(h["id"])
	var key: String = p._node(id)
	var gold := GameCrown.tribute(d, h)
	if gold > 0:
		p._reason(_t("tribute_card", {"gold": _num(gold)}))
	var g := GameCrown.governor(d, id)
	if not g.is_empty():
		p._line(_t("governor_line", {"name": g["name"], "town": h["name"], "order": _num(int(GameCrown.data()["governor"]["order"])), "heir": d.heir.name}))
	if p._open != id:
		return
	if not g.is_empty():
		p._button(_t("governor_call", {"name": g["name"]}), func(): p._act(GameCrown.appoint(d, id, "")), GameCrown.governor_error(d, id), "Recall_" + key)
		return
	p._line(_t("governor_none", {"town": h["name"]}))
	var free := GameCrown.free_relatives(d)
	if free.is_empty():
		p._reason(_t("governor_nobody", {"age": _num(GameKingdom.ADULT)}))
		return
	var open: bool = p._deal == "post:" + id
	p._button(_t("governor_hide" if open else "governor_give", {"town": h["name"]}), func(): _show(p, "" if open else "post:" + id, "Post_" + key), GameCrown.governor_error(d, id), "Post_" + key)
	if not open:
		return
	if id != GameCrown.capital(d):
		p._reason(_t("governor_tip"))
	for i in free.size():
		var who: Dictionary = free[i]
		p._button(_t("governor_pick", {"name": who["name"], "kin": _t(str(who["kin"]), {"heir": d.heir.name})}), func(): p._deal = ""; p._focus_next = "Recall_" + key; p._act(GameCrown.appoint(d, id, who["key"])), "", "Pick_%d_%s" % [i, key])


static func _back_words(d: GameDynasty) -> String:
	var left := GameCrown.years_left(d, GameKingdom._year(d))
	return _t("back_card_one" if left <= 1 else "back_card", GameCrown.back_vals(d).merged({"n": _num(left)}, true))


## The card of a town held back: who holds it and for how long, and what the heir can do about it.
static func back_row(p: Control, h: Dictionary) -> void:
	var d: GameDynasty = p.dynasty
	var key: String = p._node(str(h["id"]))
	var vals := GameCrown.back_vals(d)
	var away := GameWatch.ride(d, h) > 0.0
	_bad(p, _back_words(d), "Back_" + key)
	if GameKingdom.young_error(d) != "":
		p._reason(_t("back_young", {"heir": d.heir.name, "age": _num(GameKingdom.ADULT)}))
	p._button(_t("visit_ride" if away else "visit", vals), func(): p._act(GameCrown.visit(d)), GameCrown.visit_error(d), "Visit_" + key)
	if GameCrown.visit_error(d) == "":
		p._reason(_t("visit_tip", vals))
	p._button(_t("pay", vals), func(): p._act(GameCrown.pay(d)), GameCrown.pay_error(d), "Buy_" + key)
	if GameCrown.pay_error(d) == "":
		p._reason(_t("pay_tip", vals))
	p._button(_t("fight_ride" if away else "fight", vals), func(): p._act(GameCrown.fight(d)), GameCrown.fight_error(d), "TakeBack_" + key)
	if GameCrown.fight_error(d) == "":
		p._reason(_t("fight_tip", vals))
