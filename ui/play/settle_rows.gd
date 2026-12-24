## The settlements' part of the Kingdom panel (GameSettle, stage 2): raising a town at the ruin the heir stands by, step by step, and what a
## settlement's card says besides what every town's does. Static helpers over the panel `p` (kingdom_panel.gd), whose lines, buttons and
## questions they use; what is being decided is kept in the panel's `settle`: {found (GameSettle.survey), name, tries}. It draws what
## GameSettle reads and calls its actions; it computes nothing. The ground is only paced out when the button is pressed.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameSettle.text(key, vals)


static func _n(v: Variant) -> String:
	return GameText.num(int(v))


## The section for a ruin that could be raised: why not, what lives there, the ground, the name, the hall. Needs `p.site`, the landmark's id.
static func offer(p: Control) -> void:
	var d: GameDynasty = p.dynasty
	var lm := GameWildsSites.get_landmark(d, p.site)
	p._heading(_t("heading"), _t("tip"))
	if lm.is_empty():
		p._line(_t("not_ruin"), true)
		return
	p._line(_t("intro", {"heir": d.heir.name}))
	var why := GameSettle.site_error(d, lm)
	if why != "" and not GameWildsFights.cleared(d, p.site) and why == _t("foes"):
		p._line(why)
		var plan := GameSettle.fight_plan(d, lm)
		p._button(_t("drive"), func(): _drive(p, lm), _t("drive_wait") if plan.is_empty() or p.sandbox == null else "", "Drive")
		if not plan.is_empty():
			p._reason(str(plan["text"]))
		return
	if not p.settle.has("found"):
		p._button(_t("pace"), func(): _pace(p, lm), why, "Pace")
		return
	var found: Dictionary = p.settle["found"]
	var none := GameSettle.room_error(found)
	if none != "":
		p._line(none)
		return
	p._line(_t("room", {"n": _n((found["lots"] as Array).size() - 1)}))
	p._line(_t("name_label"))
	var row: HFlowContainer = p._flow("NameRow")
	var e := LineEdit.new()
	e.name = "TownName"
	e.text = str(p.settle["name"])
	e.max_length = int(GameKingdom.data()["limits"]["name"])
	e.tooltip_text = _t("name_tip")
	e.custom_minimum_size = Vector2(260, 44)
	e.text_changed.connect(func(t: String): p.settle["name"] = t)
	row.add_child(e)
	var other := Kit.button(_t("name_other"), func(): _rename(p, lm), Vector2(150, 44))
	other.name = "OtherName"
	row.add_child(other)
	var cost: Dictionary = GameSettle.data()["hall"]
	var vals := {"gold": _n(GameSettle.hall_gold(d)), "timber": _n(cost["timber"]), "stone": _n(cost["stone"]), "town": GameSettle.clean_name(str(p.settle["name"])), "pct": p._pct(float(GameKingdom.data()["charter"]["refund"]))}
	if p._asking == "raise":
		p._ask(_t("raise_ask", vals), func(): _raise(p, lm), "Raise")
		return
	p._button(_t("raise", vals), func(): _ask_raise(p, lm), GameSettle.raise_error(d, lm, suggested(p, lm), found), "Raise")


## A name that is free, for telling what else stands in the way (the name typed is checked when the button is pressed).
static func suggested(p: Control, lm: Dictionary) -> String:
	return GameSettle.suggest(p.dynasty, lm, int(p.settle["tries"]))


static func _drive(p: Control, lm: Dictionary) -> void:
	var plan := GameSettle.fight_plan(p.dynasty, lm)
	if not plan.is_empty() and p.sandbox != null and p.sandbox.begin_landmark_fight(lm, plan):
		p._act({"ok": true})


## The ground is judged behind a line that says so: it takes a moment the first time.
static func _pace(p: Control, lm: Dictionary) -> void:
	var b := p.find_child("Pace", true, false) as Button
	if b != null:
		b.text = _t("pacing", {"heir": p.dynasty.heir.name})
		b.disabled = true
	if p.is_inside_tree():
		for i in 2:
			await p.get_tree().process_frame
		if not is_instance_valid(p) or not p.is_inside_tree() or p.is_queued_for_deletion():
			return
	p.settle = {"found": GameSettle.survey(p.dynasty, lm), "name": "", "tries": 0}
	p.settle["name"] = suggested(p, lm)
	p._focus_next = "Raise"
	p._build()


static func _rename(p: Control, lm: Dictionary) -> void:
	p.settle["tries"] = int(p.settle["tries"]) + 1
	p.settle["name"] = suggested(p, lm)
	p._build()


static func _ask_raise(p: Control, lm: Dictionary) -> void:
	var why := GameSettle.name_error(p.dynasty, str(p.settle["name"]))
	if why != "":
		p._act({"ok": false, "message": why})
		return
	p._ask_first("raise")


static func _raise(p: Control, lm: Dictionary) -> void:
	var id := GameSettle.id_of(lm)
	var res := GameSettle.raise_hall(p.dynasty, lm, str(p.settle["name"]))
	p._asking = ""
	if bool(res["ok"]):
		p.settle = {}
		p._open = id
		p._focus_next = "Manage_" + p._node(id)
	p._act(res)


# ---------------------------------------------------------------- a settlement's card

## The first line of its card, in place of a chartered town's.
static func title(d: GameDynasty, h: Dictionary) -> String:
	return _t("card", {"town": h["name"], "tier": GameSettle.tier(int(h["homes"]))["name"], "year": _n(h["since"]), "heir": d.heir.name})


## What it brings in while it is too small for a reeve ("" once it keeps one: the card's own line then).
static func money(d: GameDynasty, h: Dictionary) -> String:
	if not GameSettle.no_reeve(h):
		return ""
	var gross := GameKingdom.dues(d, h)
	return _t("card_money", {"gross": _n(gross), "share": _n(gross * int(h["share"]) / 100), "heir": d.heir.name})


## Its homes, who may come and why, and what the next size needs.
static func row(p: Control, h: Dictionary) -> void:
	if not h.has("site"):
		return
	var d: GameDynasty = p.dynasty
	var y := GameKingdom._year(d)
	if not GameSettle.hall_done(h, y):
		p._line(_t("card_hall", {"year": _n(h["site"]["lots"][0][5])}))
		return
	var n := GameSettle.homes(h, y)
	var empty := int(n["built"]) - int(h["homes"])
	p._line(_t("card_homes", {"filled": _n(h["homes"]), "empty": _n(empty), "building": _n(n["building"]), "room": _n(n["free"])}))
	if empty <= 0:
		p._reason(_t("no_empty"))
	else:
		var why := ", ".join(GameSettle.chance_parts(h, GameCrown.settlers(d)).map(func(c): return _t("why_" + str(c[0]), {"n": ("+" if int(c[1]) > 0 else "-") + _n(absi(int(c[1])))})))
		p._reason(_t("chance" if GameSettle.chance(h, GameCrown.settlers(d)) > 0 else "chance_none", {"pct": _n(GameSettle.chance(h, GameCrown.settlers(d))), "why": why}))
	var next := GameSettle.next_tier(int(h["homes"]))
	if not next.is_empty() and int(n["built"]) + int(n["building"]) + int(n["free"]) >= int(next["homes"]):
		p._reason(_t("next_tier", {"n": _n(next["homes"]), "tier": next["name"]}))


## Its own button behind Manage: another home.
static func orders(p: Control, h: Dictionary, key: String) -> void:
	if not h.has("site"):
		return
	var d: GameDynasty = p.dynasty
	var id := str(h["id"])
	var c: Dictionary = GameSettle.data()["home"]
	var why := GameSettle.home_error(d, id)
	p._button(_t("home", {"gold": _n(GameSettle.home_gold(d)), "timber": _n(c["timber"]), "stone": _n(c["stone"])}), func(): p._act(GameSettle.build_home(d, id)), why, "Home_" + key)
	if why == "":
		p._reason(_t("home_chest" if GameSettle.chest_pays(d, h) else "home_purse", {"heir": d.heir.name}))
