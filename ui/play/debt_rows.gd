## What the house owes, on the Estate and Bloodline panels alike: the debt, the bank's warning, the loans on offer, paying back, and what
## falling behind brings. It draws what GameDebts reads and calls its actions. `panel` lends its own _line, _reason, _flow and _act.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")


static func add(panel: Control, body: Control, d: GameDynasty) -> void:
	panel._line(GameDebts.debt_line(d), GameDebts.owed(d) == 0)
	var warn := GameDebts.warning(d)
	if warn != "":
		var l := Kit.label(warn, 15, Kit.bad())   # (a label of its own: the skin colours a label once)
		l.name = "BankWarning"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	var why := GameDebts.borrow_error(d)
	if GameDebts.owed(d) <= 0:
		var r := GameDebts.record(d)
		var key := "record_plain" if int(r["kept"]) == 0 and int(r["broken"]) == 0 else ("record_good" if int(r["broken"]) == 0 else ("record_bad" if int(r["kept"]) == 0 else "record_mixed"))
		panel._line(GameBloodline.text("loan_credit", {"gold": GameText.num(GameDebts.credit(d)), "record": GameBloodline.text(key, {"kept": GameText.num(int(r["kept"])), "broken": GameText.num(int(r["broken"]))})}))
	var row: Control = panel._flow("Loans")
	if GameDebts.owed(d) > 0:
		var clear := GameDebts.to_clear(d)
		_pay(panel, row, d, "Repay", GameBloodline.text("repay", {"gold": GameText.num(mini(d.heir.gold, clear))}), -1)
		var part := ceili(float(clear) / 4.0)
		if d.heir.gold > part:
			_pay(panel, row, d, "RepayPart", GameBloodline.text("repay_part", {"gold": GameText.num(part)}), part)
	else:
		for amount in GameDebts.offers(d):
			var a := int(amount)
			var b := Kit.button(GameBloodline.text("loan_take", {"gold": GameText.num(a)}), func(): panel._act(GameDebts.borrow(d, a)), Vector2(0, 44))
			b.disabled = why != ""
			row.add_child(b)
		if why != "":
			panel._reason(why)
	panel._reason(GameBloodline.text("terms_heading"))
	for t in GameDebts.term_lines(d):
		panel._reason(t)


static func _pay(panel: Control, row: Control, d: GameDynasty, node_name: String, words: String, most: int) -> void:
	var b := Kit.button(words, func(): panel._act(GameDebts.repay(d, most)), Vector2(0, 44))
	b.name = node_name
	b.disabled = d.heir.gold <= 0
	row.add_child(b)
