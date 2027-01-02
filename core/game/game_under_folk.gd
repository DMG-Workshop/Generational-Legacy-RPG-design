## The people of the underworld (data/world/underworld.json `folk`, `errands`): the dwarves of Karak Ostrum in its hall, and the small camp
## of the Last Lamp in the fungus woods. Each stands at a spot of their own (GameUnderLand) and answers Use with a panel of what can be done
## with them (`options`, `act`): an errand to take or hand in, a bed, and at the scale the hold's whole trade, which is GameFrontier's own
## (the same wares, prices, standing and rules as the Frontier panel: `GameFrontier.trade_error` lets a heir who stands in the hold trade).
## Walking into the hall opens the hold to the house as seeking it out does, and errands raise the standing.
## Errands of several steps, the bond between the two holds and the trade of the second are GameUnderTales'.
## Errands are kept in `GameDynasty.under["errands"]` {id: {state: "taken" | "done", progress}}; a family errand: a later heir carries it on.
class_name GameUnderFolk
extends RefCounted

const KINDS := ["kill", "bring", "find"]


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameUnderworld.text(key, vals)


static func def(id: String) -> Dictionary:
	return GameUnderLand.data()["folk"].get(id, {})


static func errand(id: String) -> Dictionary:
	return GameUnderLand.data()["errands"].get(id, {})


# ---------------------------------------------------------------- errands

static func _all(d: GameDynasty) -> Dictionary:
	return d.under.get("errands", {})


static func state(d: GameDynasty, id: String) -> String:
	return str((_all(d).get(id, {}) as Dictionary).get("state", ""))


static func _put(d: GameDynasty, id: String, st: String, n: int) -> void:
	var all := _all(d)
	all[id] = {"state": st, "progress": n}
	d.under["errands"] = all


static func goal(id: String) -> int:
	return maxi(1, int(errand(id).get("count", 1)))


## How far an errand (or the step it is at) is: kills counted, what the stores hold of what is asked for, a landmark found.
static func progress(d: GameDynasty, id: String) -> int:
	var e := errand(id)
	if e.has("steps"):
		return GameUnderTales.progress(d, id)
	match str(e["kind"]):
		"bring":
			return mini(goal(id), GameCraft.have(d, str(e["material"])))
		"find":
			return 1 if GameUnderworld.found(d, "m:" + str(e["mark"])) else 0
	return mini(goal(id), int((_all(d).get(id, {}) as Dictionary).get("progress", 0)))


static func asks(id: String) -> String:
	var e := errand(id)
	match str(e["kind"]):
		"bring":
			return _t("do_bring", {"of": GameText.num(goal(id)), "material": GameMaterials.name_of(str(e["material"])).to_lower()})
		"find":
			return _t("do_find", {"name": str(GameUnderLand.data()["landmarks"][str(e["mark"])]["name"])})
	var names: Array = (e["targets"] as Array).map(func(t): return str(GameCombat.creature_def(str(t)).get("name", t)).to_lower())
	return _t("do_kill", {"of": GameText.num(goal(id)), "list": GameMessages.text("life", "list_comma").join(names)})


## The errand a person has for the house now: the first of theirs not done that may be asked for yet, "" for none.
static func errand_of(d: GameDynasty, who: String) -> String:
	for e in def(who).get("errands", []):
		if state(d, str(e)) != "done" and GameUnderTales.ready(d, str(e)):
			return str(e)
	return ""


static func giver(id: String) -> String:
	for who in GameUnderLand.data()["folk"]:
		if id in def(who).get("errands", []):
			return str(def(who)["name"])
	return ""


static func gold(d: GameDynasty, id: String) -> int:
	return GameUnderworld.gold_of(d, float(errand(id)["gold"]))


static func xp(d: GameDynasty, id: String) -> int:
	return int(round(float(errand(id)["xp"]) * GameData.xp_level_scale(d.heir.level)))


static func _tell(d: GameDynasty, id: String) -> String:
	var n := progress(d, id)
	if n >= goal(id):
		return _t("errand_done", {"name": str(errand(id)["name"]), "who": giver(id)})
	return _t("errand_count", {"name": str(errand(id)["name"]), "n": GameText.num(n), "of": GameText.num(goal(id))})


## A creature killed below: the lines of the errands it counts for.
static func on_kill(d: GameDynasty, creature: String) -> Array:
	var out: Array = []
	for id in _all(d).keys():
		var e := errand(str(id))
		if state(d, str(id)) == "taken" and str(e.get("kind", "")) == "kill" and creature in e["targets"] and progress(d, str(id)) < goal(str(id)):
			_put(d, str(id), "taken", progress(d, str(id)) + 1)
			out.append(_tell(d, str(id)))
	out.append_array(GameUnderTales.on_kill(d, creature))
	return out


## A landmark found: the lines of the errands that asked for it.
static func on_find(d: GameDynasty, mark: String) -> Array:
	var out: Array = []
	for id in _all(d):
		if state(d, str(id)) == "taken" and str(errand(str(id)).get("mark", "")) == mark:
			out.append(_tell(d, str(id)))
	return out


static func load_errands(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for id in v:
		if typeof(id) != TYPE_STRING or errand(id).is_empty() or typeof(v[id]) != TYPE_DICTIONARY:
			continue
		var st: Variant = v[id].get("state")
		if typeof(st) != TYPE_STRING or st not in ["taken", "done"]:
			continue
		if GameUnderTales.stepped(id):
			out[id] = GameUnderTales.load_row(id, v[id])
			continue
		var n: Variant = v[id].get("progress", 0)
		out[id] = {"state": st, "progress": clampi(int(n), 0, goal(id)) if typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) else 0}
	return out


# ---------------------------------------------------------------- the hold

## Whether the heir stands in the dwarves' hall now (their trade is open there: GameFrontier.trade_error).
static func at_hold(d: GameDynasty) -> bool:
	var at: Dictionary = d.under.get("at", {})
	if at.is_empty() or int(at["gen"]) != d.gen:
		return false
	var lay := GameUnderLand.layout(d.seed_value, str(at["band"]))
	return str(lay["caverns"][GameUnderLand.cavern_at(lay, int(at["x"]), int(at["z"]))]["settled"]) == "hold"


## The first time the house walks in: its gates are open from then on (as seeking it out from the Frontier panel does).
static func meet_hold(sb: GameSandbox) -> void:
	if not GameUnderworld.find(sb.d, "hold"):
		return
	GameFrontier.welcome(sb.d)
	var line := _t("hold_met", {"name": str(GameFrontier.data()["hold"]["name"])})
	sb.log.append({"kind": "arrive", "text": line})
	sb.d._say(line)


# ---------------------------------------------------------------- talking

## What a person says now: their thanks or their asking while an errand is on, else their own line (the ones who know the place, a hint).
static func line(d: GameDynasty, who: String) -> String:
	var f := def(who)
	var e := errand_of(d, who)
	if e != "" and state(d, e) == "":
		return str(errand(e)["ask"])
	if e == "" and f.has("wait") and (f["errands"] as Array).any(func(x): return state(d, str(x)) == ""):   # (something of theirs waits for another errand)
		return str(f["wait"])
	if str(f.get("does", "")) == "hints":
		var hints: Array = f.get("hints", GameUnderLand.data()["text"]["hints"])
		return str(hints[absi(hash([d.seed_value, who, floori(d.world.year * 6.0)])) % hints.size()])
	return str(f["line"])


static func _bed_gold(d: GameDynasty, who: String) -> int:
	var fee := float(def(who).get("fee", 8.0 if who.begins_with("hold") else 0.0))
	return 0 if fee <= 0.0 else GameUnderworld.gold_of(d, fee)


## What a person has to do with errands now: the steps under way that are done with them, and the one they ask for or pay.
static func errand_options(d: GameDynasty, who: String) -> Array:
	var out := GameUnderTales.options(d, who)
	var e := errand_of(d, who)
	if e != "" and errand(e).has("steps"):
		if state(d, e) == "":
			out.append({"id": "take:" + e, "label": _t("take", {"name": str(errand(e)["name"])}), "why": "",
				"note": _t("take_steps", {"steps": (errand(e)["steps"] as Array).size(), "what": GameUnderTales.first_words(e), "gold": GameText.num(gold(d, e)), "xp": GameText.num(xp(d, e))})})
	elif e != "":
		var pay := {"what": asks(e), "gold": GameText.num(gold(d, e)), "xp": GameText.num(xp(d, e))}
		if state(d, e) == "":
			out.append({"id": "take:" + e, "label": _t("take", {"name": str(errand(e)["name"])}), "note": _t("take_note", pay), "why": ""})
		else:
			var n := progress(d, e)
			out.append({"id": "pay:" + e, "label": _t("hand_in", {"name": str(errand(e)["name"])}), "note": _t("hand_in_note", {"what": asks(e), "n": GameText.num(n), "of": GameText.num(goal(e))}),
				"why": "" if n >= goal(e) else _t("not_yet")})
	return out


## What can be done with a person: [{id, label, note, why}] (why it cannot be done now, "" when it can).
static func options(d: GameDynasty, who: String) -> Array:
	var out := errand_options(d, who)
	var f := def(who)
	match str(f.get("does", "")):
		"rest":
			var fee := _bed_gold(d, who)
			out.append({"id": "rest", "label": _t("rest"), "note": _t("rest_note" if fee == 0 else "bed_gold", {"h": d.heir.name, "gold": GameText.num(fee)}), "why": "" if d.heir.gold >= fee else _t("poor")})
		"trade":
			var hold: Dictionary = GameFrontier.data()["hold"]
			var shut := GameFrontier.trade_error(d, true)
			for i in (hold["wares"] as Array).size():
				var w: Dictionary = hold["wares"][i]
				var price := GameFrontier.ware_price(d, i)
				out.append({"id": "buy:%d" % i, "label": GameFrontier.text("hold_buy", {"qty": GameText.num(int(w["qty"])), "material": GameMaterials.name_of(str(w["material"])).to_lower(), "gold": GameText.num(price)}),
					"note": _t("buy_note"), "why": shut if shut != "" else ("" if d.heir.gold >= price else _t("poor"))})
			for m in hold["buys"]:
				var have := GameCraft.have(d, str(m))
				if have > 0:
					out.append({"id": "sell:" + str(m), "label": GameFrontier.text("hold_sell", {"qty": GameText.num(mini(int(hold["lot"]), have)), "material": GameMaterials.name_of(str(m)).to_lower(), "gold": GameText.num(GameFrontier.sell_price(d, str(m)))}),
						"note": _t("sell_note", {"n": GameText.num(have)}), "why": shut})
			out.append_array(GameUnderTales.wares(d, who))
		"wares":
			out.append_array(GameUnderTales.wares(d, who))
	return out


## The standing with the hold in words, for the hold's own people ("" for the camp's), and how the two holds stand once the house knows of both.
static func standing_line(d: GameDynasty, who: String) -> String:
	if who.begins_with("still"):
		return GameUnderTales.standing_line(d, who)
	var bond := GameUnderTales.standing_line(d, who) if who.begins_with("hold") else ""
	return (_own_standing(d, who) + " " + bond).strip_edges()


static func _own_standing(d: GameDynasty, who: String) -> String:
	return _t("standing", {"n": GameText.num(GameFrontier.standing(d)), "tier": str(GameFrontier.tier(d)["name"])}) if who.begins_with("hold") and GameFrontier.hold_open(d) else ""


## Does one of `options` (through GameUnderworld.command). {ok, lines}.
static func act(d: GameDynasty, who: String, id: String) -> Dictionary:
	var opt := {}
	for o in options(d, who):
		if str(o["id"]) == id:
			opt = o
	if opt.is_empty() or str(opt["why"]) != "":
		return {"ok": false, "lines": [str(opt.get("why", _t("busy")))]}
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"take":
			_put(d, what, "taken", 0)
			var l := _t("taken", {"h": d.heir.name, "name": str(errand(what)["name"])})
			d._say(l)
			return {"ok": true, "lines": [l] + ([_t("step_next", {"what": GameUnderTales.words(d, what)})] if errand(what).has("steps") else [])}
		"pay":
			return _pay(d, what)
		"rest":
			d.heir.gold -= _bed_gold(d, who)
			return {"ok": true, "lines": [_t("rests", {"h": d.heir.name})] + d.rest_for(float(GameUnderLand.setting("rest_years"))).slice(1)}
		"buy", "sell":
			var r := GameFrontier.buy_ware(d, int(what), true) if id.begins_with("buy") else GameFrontier.sell_goods(d, what, true)
			return {"ok": bool(r.get("ok", false)), "lines": r["lines"] if r.has("lines") else [str(r.get("message", ""))]}
		"step", "ride", "ware", "swap":
			return GameUnderTales.act(d, who, id)
	return {"ok": false, "lines": [_t("busy")]}


static func _pay(d: GameDynasty, id: String) -> Dictionary:
	var e := errand(id)
	if str(e["kind"]) == "bring":
		GameCraft.add_material(d, str(e["material"]), -goal(id))
	var g := gold(d, id)
	var x := xp(d, id)
	_put(d, id, "done", goal(id))
	d.heir.gold += g
	var lines: Array = [_t("paid", {"thanks": str(e["thanks"]), "h": d.heir.name, "gold": GameText.num(g), "xp": GameText.num(x)})]
	d._say(lines[0])
	if d.heir.gain_xp(x) > 0:
		lines.append(GameMessages.text("life", "level_up_named", {"name": d.heir.name, "level": GameText.num(d.heir.level)}))
	if int(e["standing"]) > 0:
		GameFrontier.welcome(d)
		GameFrontier._rise(d, int(e["standing"]), lines)
	return {"ok": true, "lines": lines}


static func validate() -> Array:
	var bad: Array = []
	var dat := GameUnderLand.data()
	for id in dat["folk"]:
		var f: Dictionary = dat["folk"][id]
		for k in ["name", "race", "class", "color", "line"]:
			if not f.has(k):
				bad.append("underworld.json: %s has no %s" % [id, k])
		if not GameData.races.has(str(f.get("race", ""))) or not GameData.classes.has(str(f.get("class", ""))):
			bad.append("underworld.json: %s has an unknown race or class" % id)
		if str(f.get("does", "")) not in ["", "trade", "rest", "hints", "wares"]:
			bad.append("underworld.json: %s does an unknown thing" % id)
		for e in f.get("errands", []):
			if not dat["errands"].has(str(e)):
				bad.append("underworld.json: %s asks for the unknown errand %s" % [id, e])
	for id in dat["errands"]:
		var e: Dictionary = dat["errands"][id]
		if e.has("steps"):   # (GameUnderTales.validate has the rest)
			for k in ["name", "gold", "xp", "ask", "endings"]:
				if not e.has(k):
					bad.append("under_hold.json: the errand %s has no %s" % [id, k])
			if giver(str(id)) == "":
				bad.append("under_hold.json: nobody asks for the errand %s" % id)
			continue
		for k in ["name", "kind", "gold", "xp", "standing", "ask", "thanks"]:
			if not e.has(k):
				bad.append("underworld.json: the errand %s has no %s" % [id, k])
		if giver(str(id)) == "":
			bad.append("underworld.json: nobody asks for the errand %s" % id)
		match str(e.get("kind", "")):
			"kill":
				var there: Array = GameUnderLand.bosses()
				for l in dat["lands"]:
					there.append_array((dat["lands"][l]["foes"] as Array).map(func(x): return str(x["id"])))
				for t in e["targets"]:
					if str(t) not in there:
						bad.append("underworld.json: the errand %s hunts %s, who is not below" % [id, t])
			"bring":
				if not GameMaterials.has(str(e["material"])):
					bad.append("underworld.json: the errand %s asks for an unknown material" % id)
			"find":
				if not dat["landmarks"].has(str(e["mark"])):
					bad.append("underworld.json: the errand %s asks for an unknown landmark" % id)
			_:
				bad.append("underworld.json: the errand %s is of an unknown kind" % id)
	return bad
