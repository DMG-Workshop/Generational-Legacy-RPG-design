## The Bloodline panel (roadmap items 70-79): the house's motto, crest and traditions, its kin, claimants and fostered children,
## a regent, marriage ties, debts and oaths, and what GameFamilyDrama and GameHeirship bring: feuds, matches, brothers
## and sisters, who inherits and who disputes it, branches of the family. It draws what GameBloodline, GameKin, GameMatches, GameDebts and GameFamilyDrama read and calls their
## actions; it computes nothing. A button that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const DebtRows := preload("res://ui/play/debt_rows.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer
var _shape := 0
var _field := 0
var _charge := 0
var _seek := -1   # the child whose offers are shown
var _deal := -1   # the child the heir is dealing with over who inherits


func _ready() -> void:
	var v := Kit.overlay(self, GameBloodline.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "BloodlineScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	var c := GameBloodline.crest_of(dynasty)
	if not c.is_empty():
		var parts := GameBloodline.crest_parts()
		_shape = maxi(0, (parts["shapes"] as Array).find(c["shape"]))
		_charge = maxi(0, (parts["charges"] as Array).find(c["charge"]))
		for i in (parts["fields"] as Array).size():
			if str(parts["fields"][i]["id"]) == str(c["field"]):
				_field = i
	_build()


func _build() -> void:
	Kit.clear(_body)
	if GameFamilyDrama.on(dynasty):   # (from the first marriage chosen, in a house founded with these rules)
		_dispute()
		_matter()
		_feuds()
		_branches()
		_children()
		_inherit()
	_house()
	_kin()
	_ties()
	_debts()
	_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))


# ---------------------------------------------------------------- family matters, feuds, the children (GameFamilyDrama)

func _matter() -> void:
	_heading(GameFamilyDrama.text("heading"))
	var m := GameFamilyDrama.matter(dynasty)
	if m.is_empty():
		_line(GameFamilyDrama.text("matter_none"), true)
		return
	_body.add_child(_wrapped(Kit.label(str(m["title"]), 16, Kit.ACCENT)))
	_line(str(m["text"]))
	for c in m["choices"]:
		var id := str(c["id"])
		_choice("Matter_%s" % id, str(c["label"]), func(): return GameFamilyDrama.answer(dynasty, id), str(c["why_not"]))
	_reason(GameFamilyDrama.text("matter_until", {"year": GameText.num(int(m["until"]))}))


## Someone will not accept the heir (GameHeirship): what may be done about it.
func _dispute() -> void:
	var q := GameHeirship.question(dynasty)
	if q.is_empty():
		return
	_heading(str(q["title"]))
	_line(str(q["text"]))
	for c in q["choices"]:
		_kin_choice("Dispute_%s" % c["id"], str(c["label"]), str(c["id"]), -1, "", str(c["why_not"]), str(c["tip"]))
	_reason(str(q["until"]))


## The branches of the family, at peace, silent or at feud, and the swords one of them has hired.
func _branches() -> void:
	var list := GameHeirship.branches(dynasty)
	if list.is_empty():
		return
	_heading(GameHeirship.text("branch_heading"))
	for i in list.size():
		var b: Dictionary = list[i]
		_line(GameHeirship.branch_line(dynasty, b))
		if b.has("raid"):
			_kin_choice("Ride_%d" % i, GameHeirship.text("raid_ride"), "ride", i, "", GameHeirship.ride_error(dynasty, b), GameHeirship.text("raid_ride_tip"))
			_kin_choice("Walls_%d" % i, GameHeirship.text("raid_walls"), "walls", i, "", GameHeirship.raid_error(dynasty, b))
		if str(b["mood"]) != "warm":
			_kin_choice("Peace_%d" % i, GameHeirship.text("peace", {"house": dynasty.dynasty_name, "seat": b["seat"], "gold": GameText.num(GameHeirship.peace_cost(dynasty, b))}), "peace", i, "", GameHeirship.peace_error(dynasty, b))


## Who will inherit: each child's claim, what they want and how they take it, and what the heir can do for the one opened.
func _inherit() -> void:
	var home := GameFamilyDrama.at_home(dynasty)
	if home.size() < 2:
		return
	_heading(GameHeirship.text("heading"))
	_line(GameHeirship.text("note"), true)
	for c in home:
		var kid: GameHeir = c
		var id := kid.id
		var name := {"name": kid.name}
		_line(GameHeirship.claim_line(dynasty, kid))
		if _deal != id:
			_choice("Deal_%d" % id, GameHeirship.text("open", name), func() -> Dictionary:
				_deal = id
				return {"ok": true}, "")
			continue
		_kin_choice("Talk", GameHeirship.text("talk", name), "talk", id, "", GameHeirship.talk_error(dynasty, kid))
		_kin_choice("Gift", GameHeirship.text("gift", {"name": kid.name, "gold": GameText.num(GameHeirship.gift_cost(dynasty))}), "gift", id, "", GameHeirship.gift_error(dynasty, kid))
		if GameHeirship.pledge_of(dynasty, kid).is_empty():
			for k in GameHeirship.PLEDGES:
				var vals := {"name": kid.name, "town": GameHeirship.spare_town(dynasty).get("name", ""), "pct": GameText.num(roundi(GameHeirship.setting("pledge_gold_share") * 100.0))}
				if k != "town" or vals["town"] != "":
					_kin_choice("Pledge_%s" % k, GameHeirship.text("give_" + k, vals), "pledge", id, k, GameHeirship.pledge_error(dynasty, kid, k))
			_reason(GameHeirship.text("pledge_thing"))
		else:
			_kin_choice("Unpledge", GameHeirship.text("unpledge", name), "unpledge", id, "", "", GameHeirship.text("unpledge_tip"))
		var other := GameHeirship.contest_with(dynasty, kid)
		if other != null:
			_kin_choice("Contest", GameHeirship.text("contest", {"name": kid.name, "other": other.name}), "contest", id, "", GameHeirship.contest_error(dynasty, kid), GameHeirship.text("contest_tip"))
		_kin_choice("Honour", GameHeirship.text("honour", {"name": kid.name, "gold": GameText.num(GameHeirship.honour_cost(dynasty))}), "honour", id, "", GameHeirship.honour_error(dynasty, kid), GameHeirship.text("honour_tip"))
		_choice("DealClose", GameHeirship.text("close"), func() -> Dictionary:
			_deal = -1
			return {"ok": true}, "")


## A button for one of GameHeirship.COMMANDS, with what it means under it (or why it cannot be done now).
func _kin_choice(name: String, words: String, what: String, who: int, kind: String, why: String, tip: String = "") -> void:
	_choice(name, words, func(): return GameHeirship.command(dynasty, what, who, kind), why)
	if why == "" and tip != "":
		_reason(tip)


func _feuds() -> void:
	_heading(GameFamilyDrama.text("feud_heading"))
	var feuds := GameFamilyDrama.feuds(dynasty)
	if feuds.is_empty():
		_line(GameFamilyDrama.text("feud_none"), true)
	for f in feuds:
		var id := str(f["rival"])
		_line(GameFamilyDrama.feud_line(dynasty, f))
		_choice("PayFeud_%s" % id, GameFamilyDrama.text("feud_pay", {"house": GameRivals.house_name(dynasty, id), "gold": GameText.num(GameFamilyDrama.pay_cost(dynasty))}),
			func(): return GameFamilyDrama.pay_feud(dynasty, id), GameFamilyDrama.pay_error(dynasty, id))


func _children() -> void:
	_heading(GameFamilyDrama.text("children_heading"))
	var home := GameFamilyDrama.at_home(dynasty)
	if home.is_empty():
		_line(GameFamilyDrama.text("children_none"), true)
	for l in GameFamilyDrama.child_lines(dynasty):
		_line(l)
	for p in GameFamilyDrama.pairs(dynasty):
		_line(GameFamilyDrama.text("pair_line", {"a": p[0].name, "b": p[1].name, "word": GameFamilyDrama.bond_word(dynasty, p[0], p[1])}))
	if home.size() > 1:
		_choice("SitDown", GameFamilyDrama.text("sit", {"gold": GameText.num(GameFamilyDrama.sit_cost(dynasty))}), func(): return GameFamilyDrama.sit_down(dynasty), GameFamilyDrama.sit_error(dynasty))
		var row := _flow("NameHeir")
		for c in home:
			var kid: GameHeir = c
			var b := Kit.button(GameFamilyDrama.text("name_heir", {"name": kid.name}), func(): _act(GameFamilyDrama.name_heir(dynasty, kid)), Vector2(0, 44))
			b.disabled = GameFamilyDrama.name_error(dynasty, kid) != ""
			row.add_child(b)
		_reason(GameFamilyDrama.text("name_tip"))
	if home.is_empty():
		return
	_heading(GameFamilyDrama.text("match_heading"))
	_line(GameFamilyDrama.text("match_note"), true)
	for m in GameFamilyDrama.matches(dynasty):
		_promise(m)
	for c in home:
		_seek_match(c)


## A promise made: the child can be heard out when it is against their wishes, and the promise broken.
func _promise(m: Dictionary) -> void:
	var kid := GameFamilyDrama.child(dynasty, int(m["id"]))
	if str(m["heart"]) == "resent":
		_choice("Hear_%d" % kid.id, GameFamilyDrama.text("hear", {"name": kid.name, "gold": GameText.num(GameFamilyDrama.hear_cost(dynasty))}), func(): return GameFamilyDrama.hear(dynasty, kid), GameFamilyDrama.hear_error(dynasty, kid))
	_choice("Break_%d" % kid.id, "%s: %s" % [kid.name, GameFamilyDrama.text("break", {"gold": GameText.num(GameFamilyDrama.break_cost(dynasty))})], func(): return GameFamilyDrama.break_match(dynasty, kid), "")
	_reason(GameFamilyDrama.text("break_tip_" + str(m["kind"]), {"house": m["house_name"]}))


func _seek_match(kid: GameHeir) -> void:
	var why := GameFamilyDrama.match_error(dynasty, kid)
	if why == GameFamilyDrama.text("match_promised", {"name": kid.name}):
		return   # (its row is above)
	if _seek != kid.id or why != "":
		_choice("Seek_%d" % kid.id, GameFamilyDrama.text("match_seek", {"name": kid.name}), func() -> Dictionary:
			_seek = kid.id
			return {"ok": true}, why)
		return
	for o in GameFamilyDrama.offers(dynasty, kid):
		var kind := str(o["kind"])
		var house := str(o["house"])
		_choice("Offer_%s" % house, GameFamilyDrama.offer_line(kid, o), func(): return GameFamilyDrama.agree(dynasty, kid, kind, house), "")
	_choice("Hide", GameFamilyDrama.text("match_hide"), func() -> Dictionary:
		_seek = -1
		return {"ok": true}, "")


## A full-width button whose words wrap, with the reason under it when it cannot be used now.
func _choice(name: String, words: String, act: Callable, why: String) -> void:
	var b := Kit.button(words, func(): _act(act.call()), Vector2(0, 44))
	b.name = name
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.disabled = why != ""
	_body.add_child(b)
	if why != "":
		_reason(why)


# ---------------------------------------------------------------- the house: motto, crest, traditions

func _house() -> void:
	_heading(GameBloodline.text("motto_heading"))
	_line(GameBloodline.motto_line(dynasty))
	if GameBloodline.motto_of(dynasty).is_empty():
		var flow := _flow("Mottos")
		for m in GameBloodline.mottos():
			var id := str(m["id"])
			var b := Kit.button("\"%s\"" % m["words"], func(): _act(GameBloodline.choose_motto(dynasty, id)), Vector2(0, 44))
			b.tooltip_text = str(m["say"])
			flow.add_child(b)
	_heading(GameBloodline.text("crest_heading"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_body.add_child(row)
	var parts := GameBloodline.crest_parts()
	var f: Dictionary = parts["fields"][_field]
	var swatch := ColorRect.new()
	swatch.name = "CrestSwatch"
	swatch.color = Color.html(str(f["color"]))
	swatch.custom_minimum_size = Vector2(44, 44)
	row.add_child(swatch)
	var shown := _wrapped(Kit.label(GameBloodline.crest_line(dynasty), 15))
	shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(shown)
	var pick := _flow("CrestPick")
	pick.add_child(Kit.button("Shape: %s" % str(parts["shapes"][_shape]).capitalize(), func(): _cycle("shape"), Vector2(0, 44)))
	pick.add_child(Kit.button("Field: %s" % f["name"], func(): _cycle("field"), Vector2(0, 44)))
	pick.add_child(Kit.button("Charge: %s" % str(parts["charges"][_charge]).capitalize(), func(): _cycle("charge"), Vector2(0, 44)))
	pick.add_child(Kit.button("Set crest", func(): _act(GameBloodline.choose_crest(dynasty, str(parts["shapes"][_shape]), str(f["id"]), str(parts["charges"][_charge]))), Vector2(0, 44)))
	_heading(GameBloodline.text("traditions_heading"))
	var kept: Array = dynasty.bloodline.get("traditions", [])
	if kept.is_empty():
		_line(GameBloodline.text("traditions_none", {"n": GameText.num(int(GameBloodline.setting("tradition_run")))}), true)
	for t in kept:
		_line(GameBloodline.text("tradition_active", {"name": t["name"], "share": GameText.num(int(round(float(GameBloodline.setting("tradition_break_share")) * 100.0)))}))
	for o in GameBloodline.offers(dynasty):
		var id := str(o["id"])
		_line(GameBloodline.text("tradition_offer", {"n": GameText.num(int(GameBloodline.setting("tradition_run"))), "name": o["name"]}))
		_body.add_child(Kit.button(GameBloodline.text("tradition_keep"), func(): _act(GameBloodline.keep_tradition(dynasty, id)), Vector2(0, 44)))


func _cycle(what: String) -> void:
	var parts := GameBloodline.crest_parts()
	match what:
		"shape":
			_shape = (_shape + 1) % (parts["shapes"] as Array).size()
		"field":
			_field = (_field + 1) % (parts["fields"] as Array).size()
		"charge":
			_charge = (_charge + 1) % (parts["charges"] as Array).size()
	_build()


# ---------------------------------------------------------------- kin, claimants, fostering, regency

func _kin() -> void:
	_heading(GameBloodline.text("kin_heading"))
	var kin := GameKin.lines(dynasty)
	if kin.is_empty():
		_line(GameBloodline.text("kin_none"), true)
	for l in kin:
		_line(l)
	_line(GameKin.regency_line(dynasty), GameKin.regent(dynasty).is_empty())
	_heading(GameBloodline.text("hidden_heading"))
	var claims := GameKin.claims(dynasty)
	if claims.is_empty():
		_line(GameBloodline.text("hidden_none"), true)
	for c in claims:
		var i := int(c["index"])
		_line(str(c["line"]))
		var row := _flow("Claim%d" % i)
		var yes := Kit.button(GameBloodline.text("hidden_accept", {"gold": GameText.num(int(GameBloodline.setting("claim_accept_gold")))}), func(): _act(GameKin.answer_claim(dynasty, i, true)), Vector2(0, 44))
		yes.disabled = dynasty.heir.gold < int(GameBloodline.setting("claim_accept_gold"))
		row.add_child(yes)
		row.add_child(Kit.button(GameBloodline.text("hidden_deny"), func(): _act(GameKin.answer_claim(dynasty, i, false)), Vector2(0, 44)))
		if yes.disabled:
			_reason(GameBloodline.text("hidden_cannot", {"gold": GameText.num(int(GameBloodline.setting("claim_accept_gold")))}))
	_heading(GameBloodline.text("foster_heading"))
	var cost := GameText.num(int(GameBloodline.setting("foster_cost")))
	_line(GameBloodline.text("foster_none", {"cost": cost}), true)
	var fb := Kit.button(GameBloodline.text("foster_do", {"cost": cost}), func(): _act(GameKin.foster(dynasty)), Vector2(0, 44))
	fb.name = "Foster"
	var why := GameKin.foster_error(dynasty)
	fb.disabled = why != ""
	_body.add_child(fb)
	if why != "":
		_reason(why)


# ---------------------------------------------------------------- marriage ties

func _ties() -> void:
	_heading(GameBloodline.text("ties_heading"))
	var ties := GameMatches.lines(dynasty)
	if ties.is_empty():
		_line(GameBloodline.text("ties_none"), true)
	for l in ties:
		_line(l)


# ---------------------------------------------------------------- debts and oaths

func _debts() -> void:
	_heading(GameBloodline.text("debts_heading"))
	DebtRows.add(self, _body, dynasty)
	_heading(GameBloodline.text("oaths_heading"))
	var o := GameDebts.oath(dynasty)
	if o.is_empty():
		_line(GameBloodline.text("oath_none", {"gold": GameText.num(int(GameBloodline.setting("oath_reward_gold")))}), true)
		var offers := GameDebts.oath_offers(dynasty)
		for i in offers.size():
			var idx := i
			_body.add_child(Kit.button(GameBloodline.text("oath_swear", {"words": offers[i]["words"]}), func(): _act(GameDebts.swear(dynasty, idx)), Vector2(0, 44)))
	else:
		_line(GameBloodline.text("oath_open", {"words": o["words"]}))
	var av := GameDebts.avenger_lines(dynasty)
	if av.is_empty():
		_line(GameBloodline.text("avenger_none"), true)
	for l in av:
		_line(l)


# ---------------------------------------------------------------- helpers

func _act(res: Dictionary) -> void:
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if dynasty.battle != null:   # a duel, or a ride out: the fight has the screen now
		queue_free()
		return
	_build()
	if not bool(res.get("ok", false)):
		_body.add_child(_wrapped(Kit.label(str(res.get("message", "")), 14, Kit.bad())))


func _heading(t: String) -> void:
	_body.add_child(Kit.label(t, 18, Kit.ACCENT))


func _line(t: String, dim: bool = false) -> void:
	_body.add_child(_wrapped(Kit.label(t, 15, Kit.dim() if dim else Kit.TEXT)))


func _reason(t: String) -> void:
	_body.add_child(_wrapped(Kit.label(t, 13, Kit.dim())))


func _flow(name: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = name
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	_body.add_child(f)
	return f


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
