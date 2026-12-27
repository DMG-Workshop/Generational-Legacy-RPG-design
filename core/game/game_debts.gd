## Inherited debts and grudges (roadmap item 79; data/dynasty/bloodline.json).
##   - Debts: the living heir may borrow from the bank (`borrow`, the Estate and Bloodline panels) up to `credit`, what the house's worth
##     (GameEstate.worth) and its record allow, and a marriage into a family in debt brings its debt (GameMatches). There is one debt at a
##     time. Interest runs each year, never past `loan_cap` times the sum. `repay` pays it early, whole or in part.
##     Falling behind goes by steps, told from the start (`term_lines`): a reminder in the due year, a warning when it has passed, after
##     `loan_grace_years` one thing taken (GameEstate.pledge: gold from the vault, a business, an animal, the goods; a share of the purse
##     when there is none), and each year after that one more and a harm to the house's name with `loan_faction`. No passing of time, however
##     long, brings more than one step. A debt passes to the next heir, who is given the warning's years afresh.
##     `credit` {kept, broken} is the record: loans paid in time lend the house more, harms less; each new heir lives one harm down.
##     A debt from before these terms (no `terms` in it) keeps its own: collectors now and then take a share of the heir's gold.
##   - Oaths: the heir may swear one oath (slay a legend that still walks, found a family, reach a level). Kept, it pays; unkept
##     at death, an avenger of the wronged waylays the next heirs for a few generations.
## Saved under GameDynasty.bloodline as `debt` {owed, due, rate, terms, cap, step, next, from, ahead}, `credit`, `oath` {id, target, words, gen} and `avengers` [{gen}].
## Only a player's choice starts any of it; every roll is on keyed dice.
class_name GameDebts
extends RefCounted

const TERMS := 1     # the bank's terms a debt made now is under (see the head of the file)
const WARNED := 2    # the steps of falling behind: 0 in time, 1 reminded, 2 warned, 3 a thing taken, 4 its name harmed too
const HARMED := 4
const MOST := 1000000000000


static func debt(d: GameDynasty) -> Dictionary:
	var v: Variant = d.bloodline.get("debt", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func owed(d: GameDynasty) -> int:
	return int(debt(d).get("owed", 0))


## Adds `gold` to what the house owes (due `loan_due_years` from now if nothing was owed). `from` is the year it was borrowed.
static func add_debt(d: GameDynasty, gold: int, from: int = -1) -> void:
	if gold <= 0:
		return
	var dt := debt(d)
	if dt.is_empty():
		dt = {"owed": 0, "due": int(floor(d.world.year)) + int(GameBloodline.setting("loan_due_years")), "rate": float(GameBloodline.setting("loan_interest"))}
		dt.merge({"terms": TERMS, "cap": 0, "step": 0, "next": int(dt["due"]) + 1, "from": from, "ahead": 0})
	dt["owed"] = int(dt["owed"]) + gold
	if dt.has("terms"):
		dt["cap"] = int(dt["cap"]) + int(float(gold) * float(GameBloodline.setting("loan_cap")))
	d.bloodline["debt"] = dt


## The house's record with the bank: {kept, broken}.
static func record(d: GameDynasty) -> Dictionary:
	return d.bloodline.get("credit", {"kept": 0, "broken": 0})


## The most the bank will lend: a sum for the name alone and a share of what the family owns, more for loans paid in time and less for
## each harm. In tens; 0 when the record is too bad.
static func credit(d: GameDynasty) -> int:
	if d.heir == null:
		return 0
	var r := record(d)
	var trust := 1.0 + float(GameBloodline.setting("loan_kept")) * float(r["kept"]) - float(GameBloodline.setting("loan_broken")) * float(r["broken"])
	var most := float(GameBloodline.setting("loan_base")) * GameData.enemy_scale(d.gen) + float(GameBloodline.setting("loan_worth_share")) * float(GameEstate.worth(d))
	return int(floor(maxf(0.0, trust) * most / 10.0)) * 10


## The sums to choose from, smallest first: shares of `credit`, none under the least the bank lends.
static func offers(d: GameDynasty) -> Array:
	var out: Array = []
	for s in GameBloodline.setting("loan_shares"):
		var n := int(floor(float(credit(d)) * float(s) / 10.0)) * 10
		if n >= least(d) and n not in out:
			out.append(n)
	return out


static func least(d: GameDynasty) -> int:
	return int(ceil(float(GameBloodline.setting("loan_min")) * GameData.enemy_scale(d.gen)))


static func borrow_error(d: GameDynasty) -> String:
	if d.state != "life" or d.heir == null:
		return GameBloodline.text("loan_mourning")
	if owed(d) > 0:
		return GameBloodline.text("loan_one")
	if credit(d) < least(d):
		return GameBloodline.text("loan_no_credit")
	if d.world.location != GameEstate.home() and not d.world.has_service(str(GameEstate.data()["vault"]["service"])):
		return GameBloodline.text("loan_where")
	return ""


## Borrows any sum from the bank's least to `credit`. Returns {ok, message}.
static func borrow(d: GameDynasty, amount: int) -> Dictionary:
	var why := borrow_error(d)
	if why == "" and (amount < least(d) or amount > credit(d)):
		why = GameBloodline.text("loan_sum", {"least": GameText.num(least(d)), "most": GameText.num(credit(d))})
	if why != "":
		return {"ok": false, "message": why}
	d.heir.gold += amount
	add_debt(d, amount, _year(d))
	var dt := debt(d)
	var line := GameBloodline.text("loan_taken", {"heir": d.heir.name, "gold": GameText.num(amount), "owed": GameText.num(int(dt["owed"])), "due": GameText.num(int(dt["due"]))})
	d._say(line)
	return {"ok": true, "message": line}


static func _year(d: GameDynasty) -> int:
	return int(floor(d.world.year))


## The year's interest a loan paid back in the very year it was taken still costs: nobody borrows for an afternoon for nothing.
static func early_fee(d: GameDynasty) -> int:
	var dt := debt(d)
	if not dt.has("terms") or int(dt["from"]) != _year(d) or int(dt["ahead"]) > 0:
		return 0
	return int(ceil(float(dt["owed"]) * float(dt["rate"])))


## What paying the whole debt off costs now.
static func to_clear(d: GameDynasty) -> int:
	return owed(d) + early_fee(d)


## Whether the house has let a debt fall due unpaid: until it is cleared, a will leaves nothing by name.
static func behind(d: GameDynasty) -> bool:
	return int(debt(d).get("step", 0)) >= WARNED


## Pays what the heir can of the debt, or no more than `most` of it. Returns {ok, message}.
static func repay(d: GameDynasty, most: int = -1) -> Dictionary:
	var dt := debt(d)
	if dt.is_empty() or d.heir == null:
		return {"ok": false, "message": GameBloodline.text("debt_none")}
	var pay := mini(d.heir.gold, to_clear(d))
	if most >= 0:
		pay = mini(pay, most)
	if pay <= 0:
		return {"ok": false, "message": GameBloodline.text("repay_nothing", {"heir": d.heir.name})}
	var fee := early_fee(d)
	if fee > 0:
		dt["owed"] = int(dt["owed"]) + fee
		dt["ahead"] = 1   # (the coming year's interest is paid)
	d.heir.gold -= pay
	dt["owed"] = int(dt["owed"]) - pay
	var line := ""
	if int(dt["owed"]) <= 0:
		if dt.has("terms") and not behind(d) and int(dt["from"]) >= 0 and _year(d) > int(dt["from"]):   # a loan carried and paid in time
			var r := record(d)
			d.bloodline["credit"] = {"kept": mini(int(GameBloodline.setting("loan_kept_max")), int(r["kept"]) + 1), "broken": int(r["broken"])}
			GameTownMemory.bank(d, "paid", [])
		d.bloodline.erase("debt")
		line = GameBloodline.text("repaid", {"heir": d.heir.name, "gold": GameText.num(pay)})
	else:
		line = GameBloodline.text("repaid_part", {"heir": d.heir.name, "gold": GameText.num(pay), "left": GameText.num(int(dt["owed"]))})
	d._say(line)
	return {"ok": true, "message": line}


static func debt_line(d: GameDynasty) -> String:
	var dt := debt(d)
	if dt.is_empty():
		return GameBloodline.text("debt_none")
	var vals := {"gold": GameText.num(int(dt["owed"])), "due": GameText.num(int(dt["due"])), "rate": GameText.num(int(round(float(dt["rate"]) * 100.0)))}
	if dt.has("terms"):
		return GameBloodline.text("debt_late" if behind(d) else "debt_owed", vals)
	return GameBloodline.text("debt_overdue" if d.world.year > float(dt["due"]) else "debt_owed", vals)


## What the bank does when the house falls behind, step by step, for anyone about to borrow or already owing.
static func term_lines(d: GameDynasty) -> Array:
	var dt := debt(d)
	if not dt.is_empty() and not dt.has("terms"):
		return [GameBloodline.text("terms_old")]
	var vals := {"years": GameText.num(int(GameBloodline.setting("loan_due_years"))), "rate": GameText.num(int(round(float(GameBloodline.setting("loan_interest")) * 100.0))),
		"cap": GameText.num(int(GameBloodline.setting("loan_cap"))), "grace": GameText.num(int(GameBloodline.setting("loan_grace_years"))), "share": GameText.num(int(round(float(GameBloodline.setting("collector_share")) * 100.0))),
		"faction": GameFactions.name_of(str(GameBloodline.setting("loan_faction"))), "points": GameText.num(int(GameBloodline.setting("loan_harm_points")))}
	return ["terms_loan", "terms_1", "terms_2", "terms_3", "terms_heir"].map(func(k): return GameBloodline.text(k, vals))


## The warning that stands now, "" when the house is not behind: what the bank takes next, and when.
static func warning(d: GameDynasty) -> String:
	if not behind(d):
		return ""
	var dt := debt(d)
	return GameBloodline.text("bank_next" if int(dt["step"]) == WARNED else "bank_next_harm", {"year": GameText.num(int(dt["next"])), "thing": _taking(d)["name"], "gold": GameText.num(to_clear(d)),
		"faction": GameFactions.name_of(str(GameBloodline.setting("loan_faction")))})


## What the bank would take now: a GameEstate.pledge, or a share of the purse.
static func _taking(d: GameDynasty) -> Dictionary:
	var p := GameEstate.pledge(d, owed(d))
	if not p.is_empty():
		return p
	var gold := mini(owed(d), int(ceil(float(d.heir.gold) * float(GameBloodline.setting("collector_share")))))
	return {"what": "gold", "id": "", "name": GameBloodline.text("pledge_gold", {"gold": GameText.num(gold)}) if gold > 0 else GameBloodline.text("pledge_none"), "value": gold}


## The bank's steps, once for each passing of time (GameBloodline.on_years, after the years' interest).
static func after_years(d: GameDynasty, msgs: Array) -> void:
	var dt := debt(d)
	if not dt.has("terms"):
		return
	var y := _year(d)
	var step := int(dt["step"])
	if step == 0 and y == int(dt["due"]):
		dt["step"] = 1
		_tell(d, msgs, GameBloodline.text("bank_reminds", {"heir": d.heir.name, "gold": GameText.num(owed(d))}))
	elif y < int(dt["next"]):
		return
	elif step < WARNED:
		_warn(d, dt)
		_tell(d, msgs, GameBloodline.text("bank_warns", {"heir": d.heir.name}) + " " + warning(d))
	else:
		dt["step"] = mini(HARMED, step + 1)
		dt["next"] = y + 1
		if int(dt["step"]) == HARMED:
			var r := record(d)
			d.bloodline["credit"] = {"kept": int(r["kept"]), "broken": mini(int(GameBloodline.setting("loan_harms_max")), int(r["broken"]) + 1)}
			_tell(d, msgs, GameBloodline.text("bank_harms", {"house": d.dynasty_name, "faction": GameFactions.name_of(str(GameBloodline.setting("loan_faction")))}))
			GameTownMemory.bank(d, "debt", msgs)
		_take(d, dt, msgs)


static func _warn(d: GameDynasty, dt: Dictionary) -> void:
	dt["step"] = WARNED
	dt["next"] = _year(d) + int(GameBloodline.setting("loan_grace_years"))


## One thing goes to the bank against the debt; what it was worth over the debt comes back in gold.
static func _take(d: GameDynasty, dt: Dictionary, msgs: Array) -> void:
	var p := _taking(d)
	var value := int(p["value"])
	if value <= 0:
		_tell(d, msgs, GameBloodline.text("bank_finds_nothing"))
		return
	var pay := mini(value, int(dt["owed"]))
	if p["what"] == "gold":
		d.heir.gold -= pay
	else:
		GameEstate.seize(d, p)
		d.heir.gold += value - pay
	dt["owed"] = int(dt["owed"]) - pay
	_tell(d, msgs, GameBloodline.text("bank_takes" if value <= pay else "bank_takes_over", {"thing": p["name"], "gold": GameText.num(pay), "back": GameText.num(value - pay)}))
	if int(dt["owed"]) <= 0:
		d.bloodline.erase("debt")
		_tell(d, msgs, GameBloodline.text("bank_clear", {"house": d.dynasty_name}))


static func _tell(d: GameDynasty, msgs: Array, line: String) -> void:
	msgs.append(line)
	d._say(line)


## What the harms done to the house's name take off its standing with the faction behind the bank (GameFactions.reasons): 0 with none.
static func faction_points(d: GameDynasty, faction_id: String) -> float:
	if faction_id != str(GameBloodline.setting("loan_faction")):
		return 0.0
	return -float(record(d)["broken"]) * float(GameBloodline.setting("loan_harm_points"))


# ---------------------------------------------------------------- oaths

static func oath(d: GameDynasty) -> Dictionary:
	var v: Variant = d.bloodline.get("oath", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _oath_def(id: String) -> Dictionary:
	for o in GameBloodline.data()["oaths"]:
		if str(o["id"]) == id:
			return o
	return {}


## The oaths the heir could swear now: [{id, target, words}]. A legend oath names a legend that still walks this Age.
static func oath_offers(d: GameDynasty) -> Array:
	var out: Array = []
	if d.heir == null:
		return out
	for o in GameBloodline.data()["oaths"]:
		match str(o["what"]):
			"legend":
				var legends: Array = d.stirring_legends()
				for b in legends:
					var id := str(b.get("id", ""))
					if id != "" and not d.slain_bosses.has(id):
						out.append({"id": str(o["id"]), "target": id, "words": str(o["words"]).format({"legend": str(b.get("name", id))})})
						break
			"family":
				if not d.heir.family_founded:
					out.append({"id": str(o["id"]), "target": "", "words": str(o["words"])})
			"level":
				var lv := d.heir.level + int(o.get("levels", 4))
				out.append({"id": str(o["id"]), "target": str(lv), "words": str(o["words"]).format({"level": GameText.num(lv)})})
	return out


## Swears offer `i` of oath_offers. Returns {ok, message}.
static func swear(d: GameDynasty, i: int) -> Dictionary:
	if d.state != "life" or d.heir == null:
		return {"ok": false, "message": GameBloodline.text("loan_mourning")}
	if not oath(d).is_empty():
		return {"ok": false, "message": GameBloodline.text("oath_one", {"heir": d.heir.name})}
	var offers := oath_offers(d)
	if i < 0 or i >= offers.size():
		return {"ok": false, "message": GameBloodline.text("oath_one", {"heir": d.heir.name})}
	var o: Dictionary = offers[i]
	d.bloodline["oath"] = {"id": o["id"], "target": o["target"], "words": o["words"], "gen": d.gen}
	var line := GameBloodline.text("oath_sworn", {"heir": d.heir.name, "words": o["words"]})
	d._say(line)
	return {"ok": true, "message": line}


## Whether the oath is fulfilled now.
static func oath_kept(d: GameDynasty) -> bool:
	var o := oath(d)
	if o.is_empty() or d.heir == null:
		return false
	match str(_oath_def(str(o["id"])).get("what", "")):
		"legend":
			return d.slain_bosses.has(str(o["target"]))
		"family":
			return d.heir.family_founded
		"level":
			return d.heir.level >= int(o["target"])
	return false


## Pays a kept oath. `say` puts the line in the journal too (not at death, where GameDynasty._die says every line itself).
static func _settle_oath(d: GameDynasty, msgs: Array, say: bool = true) -> void:
	if oath_kept(d):
		var gold := int(float(GameBloodline.setting("oath_reward_gold")) * GameData.enemy_scale(d.gen))
		d.heir.gold += gold
		var line := GameBloodline.text("oath_kept", {"heir": d.heir.name, "words": oath(d)["words"], "gold": GameText.num(gold)})
		msgs.append(line)
		if say:
			d._say(line)
		d.bloodline.erase("oath")


# ---------------------------------------------------------------- hooks

## One whole year `y`: interest, collectors past the due year, an oath fulfilled, an avenger.
static func on_year(d: GameDynasty, y: int, msgs: Array) -> void:
	var h := d.heir
	var dt := debt(d)
	if not dt.is_empty():
		var more := int(ceil(float(dt["owed"]) * (1.0 + float(dt["rate"]))))
		if not dt.has("terms"):
			dt["owed"] = more
		elif int(dt["ahead"]) > 0:
			dt["ahead"] = 0
		else:
			dt["owed"] = maxi(int(dt["owed"]), mini(more, int(dt["cap"])))
		if not dt.has("terms") and float(y) > float(dt["due"]) and h.gold > 0:
			var r := GameBloodline.dice(d, ["collect", y])
			if r.randf() < float(GameBloodline.setting("collector_yearly")):
				var take := mini(int(dt["owed"]), maxi(1, int(float(h.gold) * float(GameBloodline.setting("collector_share")))))
				h.gold -= take
				dt["owed"] = int(dt["owed"]) - take
				var line := GameBloodline.text("collectors_take", {"gold": GameText.num(take), "heir": h.name})
				msgs.append(line)
				d._say(line)
				if int(dt["owed"]) <= 0:
					d.bloodline.erase("debt")
	_settle_oath(d, msgs)
	for a in d.bloodline.get("avengers", []):
		if d.gen - int(a["gen"]) >= int(GameBloodline.setting("avenger_gens")):
			continue
		var r := GameBloodline.dice(d, ["avenger", int(a["gen"]), y])
		if r.randf() < float(GameBloodline.setting("avenger_yearly")) and h.hp > 1:
			var hurt := mini(h.hp - 1, maxi(1, int(float(h.max_hp()) * float(GameBloodline.setting("avenger_hp_share")))))
			h.hp -= hurt
			var line := GameBloodline.text("avenger_strikes", {"heir": h.name, "hp": GameText.num(hurt)})
			msgs.append(line)
			d._say(line)
			break


## The heir has died: an oath still unkept sends an avenger.
static func on_death(d: GameDynasty, rec: Dictionary, msgs: Array) -> void:
	var o := oath(d)
	if o.is_empty():
		return
	if oath_kept(d):
		_settle_oath(d, msgs, false)
		return
	msgs.append(GameBloodline.text("oath_broken", {"name": str(rec.get("name", "")).get_slice(" ", 0), "words": o["words"]}))
	GameBloodline.list(d, "avengers").append({"gen": d.gen + 1})
	d.bloodline.erase("oath")


## The new heir takes over: the debt passes; avengers long gone are let go.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	if owed(d) > 0:
		msgs.append(GameBloodline.text("debt_passes", {"gold": GameText.num(owed(d)), "heir": c.name}))
		if behind(d):
			_warn(d, debt(d))
			msgs.append(GameBloodline.text("bank_new_heir", {"heir": c.name}) + " " + warning(d))
	if int(record(d)["broken"]) > 0:
		d.bloodline["credit"] = {"kept": int(record(d)["kept"]), "broken": int(record(d)["broken"]) - 1}
	var av: Array = d.bloodline.get("avengers", [])
	for i in range(av.size() - 1, -1, -1):
		if d.gen - int(av[i]["gen"]) >= int(GameBloodline.setting("avenger_gens")):
			av.remove_at(i)


static func avenger_lines(d: GameDynasty) -> Array:
	var out: Array = []
	for a in d.bloodline.get("avengers", []):
		out.append(GameBloodline.text("avenger_open", {"gen": GameText.num(int(a["gen"]))}))
	return out


# ---------------------------------------------------------------- saving

static func load_into(v: Dictionary, out: Dictionary) -> void:
	var dt: Variant = v.get("debt")
	if typeof(dt) == TYPE_DICTIONARY and GameBloodline._int(dt.get("owed"), 0) > 0:
		out["debt"] = {"owed": GameBloodline._int(dt["owed"], 0), "due": GameBloodline._int(dt.get("due"), 0),
			"rate": clampf(GameBloodline._num(dt.get("rate"), float(GameBloodline.setting("loan_interest"))), 0.0, 1.0)}
		if GameLoad.is_num(dt.get("terms")):
			var b: Dictionary = out["debt"]
			b["owed"] = GameLoad.whole(dt["owed"], 1, 1, MOST)
			b["due"] = GameLoad.whole(dt.get("due"), 0, -MOST, MOST)
			b["terms"] = TERMS
			b["cap"] = GameLoad.whole(dt.get("cap"), int(b["owed"]), 0, 2 * MOST)
			b["step"] = GameLoad.whole(dt.get("step"), 0, 0, HARMED)
			b["next"] = GameLoad.whole(dt.get("next"), int(b["due"]) + 1, -MOST, MOST)
			b["from"] = GameLoad.whole(dt.get("from"), -1, -1, MOST)
			b["ahead"] = GameLoad.whole(dt.get("ahead"), 0, 0, 1)
	var cr := GameLoad.dict(v.get("credit"))
	if not cr.is_empty():
		out["credit"] = {"kept": GameLoad.whole(cr.get("kept"), 0, 0, int(GameBloodline.setting("loan_kept_max"))), "broken": GameLoad.whole(cr.get("broken"), 0, 0, int(GameBloodline.setting("loan_harms_max")))}
	var o: Variant = v.get("oath")
	if typeof(o) == TYPE_DICTIONARY and not _oath_def(str(o.get("id", ""))).is_empty() and typeof(o.get("words")) == TYPE_STRING:
		out["oath"] = {"id": str(o["id"]), "target": str(o.get("target", "")), "words": str(o["words"]), "gen": maxi(1, GameBloodline._int(o.get("gen"), 1))}
	var av: Array = []
	if typeof(v.get("avengers")) == TYPE_ARRAY:
		for a in v["avengers"]:
			if typeof(a) == TYPE_DICTIONARY and typeof(a.get("gen")) in [TYPE_INT, TYPE_FLOAT]:
				av.append({"gen": maxi(1, GameBloodline._int(a["gen"], 1))})
	if not av.is_empty():
		out["avengers"] = av
