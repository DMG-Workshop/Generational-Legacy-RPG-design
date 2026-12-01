## Inherited debts and grudges (roadmap item 79; data/dynasty/bloodline.json).
##   - Debts: the living heir may borrow (`borrow`, the Bloodline panel) and a marriage into a family in debt brings its debt
##     (GameMatches). Interest runs each year; past the due year collectors take a share of the heir's gold now and then; a debt
##     not paid passes to the next heir. `repay` pays what the heir can.
##   - Oaths: the heir may swear one oath (slay a legend that still walks, found a family, reach a level). Kept, it pays; unkept
##     at death, an avenger of the wronged waylays the next heirs for a few generations.
## Saved under GameDynasty.bloodline as `debt` {owed, due, rate}, `oath` {id, target, words, gen} and `avengers` [{gen}].
## Only a player's choice starts any of it; every roll is on keyed dice.
class_name GameDebts
extends RefCounted


static func debt(d: GameDynasty) -> Dictionary:
	var v: Variant = d.bloodline.get("debt", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func owed(d: GameDynasty) -> int:
	return int(debt(d).get("owed", 0))


## Adds `gold` to what the house owes (due `loan_due_years` from now if nothing was owed).
static func add_debt(d: GameDynasty, gold: int) -> void:
	if gold <= 0:
		return
	var dt := debt(d)
	if dt.is_empty():
		dt = {"owed": 0, "due": int(floor(d.world.year)) + int(GameBloodline.setting("loan_due_years")), "rate": float(GameBloodline.setting("loan_interest"))}
	dt["owed"] = int(dt["owed"]) + gold
	d.bloodline["debt"] = dt


static func borrow_error(d: GameDynasty) -> String:
	if d.state != "life" or d.heir == null:
		return GameBloodline.text("loan_mourning")
	if owed(d) > 0:
		return GameBloodline.text("loan_one")
	return ""


## Borrows one of the `loans` sizes. Returns {ok, message}.
static func borrow(d: GameDynasty, amount: int) -> Dictionary:
	var why := borrow_error(d)
	if why == "" and amount not in GameBloodline.setting("loans").map(func(x): return int(x)):
		why = GameBloodline.text("loan_one")
	if why != "":
		return {"ok": false, "message": why}
	d.heir.gold += amount
	add_debt(d, amount)
	var dt := debt(d)
	var line := GameBloodline.text("loan_taken", {"heir": d.heir.name, "gold": GameText.num(amount), "owed": GameText.num(int(dt["owed"])), "due": GameText.num(int(dt["due"]))})
	d._say(line)
	return {"ok": true, "message": line}


## Pays what the heir can of the debt. Returns {ok, message}.
static func repay(d: GameDynasty) -> Dictionary:
	var dt := debt(d)
	if dt.is_empty() or d.heir == null:
		return {"ok": false, "message": GameBloodline.text("debt_none")}
	var pay := mini(d.heir.gold, int(dt["owed"]))
	if pay <= 0:
		return {"ok": false, "message": GameBloodline.text("repay_nothing", {"heir": d.heir.name})}
	d.heir.gold -= pay
	dt["owed"] = int(dt["owed"]) - pay
	var line := ""
	if int(dt["owed"]) <= 0:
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
	return GameBloodline.text("debt_overdue" if d.world.year > float(dt["due"]) else "debt_owed", vals)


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
		dt["owed"] = int(ceil(float(dt["owed"]) * (1.0 + float(dt["rate"]))))
		if float(y) > float(dt["due"]) and h.gold > 0:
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
