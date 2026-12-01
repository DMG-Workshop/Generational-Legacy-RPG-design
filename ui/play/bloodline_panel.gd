## The Bloodline panel (roadmap items 70-79): the house's motto, crest and traditions, its kin, claimants and fostered children,
## a regent, marriage ties, debts and oaths. It draws what GameBloodline, GameKin, GameMatches and GameDebts read and calls their
## actions; it computes nothing. A button that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer
var _shape := 0
var _field := 0
var _charge := 0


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
	_house()
	_kin()
	_ties()
	_debts()
	_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))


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
	_line(GameDebts.debt_line(dynasty), GameDebts.owed(dynasty) == 0)
	var row := _flow("Loans")
	var why := GameDebts.borrow_error(dynasty)
	for amount in GameBloodline.setting("loans"):
		var a := int(amount)
		var b := Kit.button(GameBloodline.text("loan_take", {"gold": GameText.num(a)}), func(): _act(GameDebts.borrow(dynasty, a)), Vector2(0, 44))
		b.disabled = why != ""
		row.add_child(b)
	if GameDebts.owed(dynasty) > 0:
		var pay := Kit.button(GameBloodline.text("repay", {"gold": GameText.num(mini(dynasty.heir.gold, GameDebts.owed(dynasty)))}), func(): _act(GameDebts.repay(dynasty)), Vector2(0, 44))
		pay.name = "Repay"
		pay.disabled = dynasty.heir.gold <= 0
		row.add_child(pay)
	if why != "":
		_reason(why)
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
