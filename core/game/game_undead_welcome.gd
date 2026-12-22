## How the towns take a party with raised dead in it (data/world/undead_welcome.json). Each walled town of the open world has a
## stance toward the dead GameRaiseDead keeps: `refuse` (the gate guards turn them away, so they wait outside the walls for as long as
## the heir is in that town), `toll` (they wait outside until the heir pays `fee` gold each, then come in; once in, shopkeepers charge
## `price` more for each, at most `price_cap`) or `welcome`. A dead one waiting outside carries `waiting` on its entry in
## GameDynasty.undead (saved only when true) and fights in no fight (GameRaiseDead.battle_units skips it); it still ages and crumbles.
## Arriving somewhere (GameDynasty.travel, GameSandbox._arrive) calls `on_arrive`; paying and sending the dead out are choices, so they
## have replay ops (undead_toll, undead_wait). On the open world a heir who walks off the town's ground has the dead with them again until
## they step back on it (`GameDynasty.undead_along`, runtime only, set by GameDeadWalk.note; the text game never sets it). Townsfolk and gate guards mention the dead (GameTalk.talk). A house with no raised dead is
## never touched: no line, no price, no fight differs, and no die is ever drawn.
class_name GameUndeadWelcome
extends RefCounted

const PATH := "res://data/world/undead_welcome.json"
const STANCES := ["refuse", "toll", "welcome"]
const TEXT := {
	"arrive_refuse": ["town", "names"], "arrive_toll": ["town", "names", "fee"], "arrive_welcome": ["town"], "rejoin": ["h"], "paid": ["h", "fee"],
	"pay_short": ["fee"], "pay_none": [], "pay_refused": ["town"], "pay_not_town": [], "waiting": ["town"], "inside": ["town"],
	"pay_button": ["fee"], "pay_tip": [], "wait_button": [], "wait_tip": [], "wait_done": [], "wait_not": [], "wait_again": ["town", "names"], "talk_pay": [], "talk_paid": [], "talk_none": [],
}
const TALK := {
	"gate_refuse": [], "gate_toll_out": ["fee"], "gate_toll_in": [], "gate_welcome": [], "folk_refuse": [], "folk_toll_out": [], "folk_toll_in": [], "folk_welcome": [],
}

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## The stance of the town `place` ("refuse", "toll", "welcome"), or "" for a place with no gate to mind.
static func stance(place: String) -> String:
	return str((data()["towns"] as Dictionary).get(place, {}).get("stance", ""))


## The stance of the town the heir is in ("" while they are out on the open world, off its ground).
static func here(d: GameDynasty) -> String:
	return "" if d.undead_along else stance(str(d.world.location))


static func _town_name(place: String) -> String:
	return str(GameWorld.place(place).get("name", place))


static func _h(parts: Array) -> int:
	return hash(parts) & 0x7fffffff


## The dead of the house waiting outside the walls: [entry].
static func waiting(d: GameDynasty) -> Array:
	return [] if d.undead_along else _turned_away(d)


## Those the guards of the town last come to have not let in, wherever the heir is now.
static func _turned_away(d: GameDynasty) -> Array:
	return d.undead.filter(func(e): return bool(e.get("waiting", false)))


## What is told when the heir walks off the ground of the town the dead wait outside of, and back onto it ("" when none are turned away).
static func left_line(d: GameDynasty) -> String:
	return "" if _turned_away(d).is_empty() else text("rejoin", {"h": d.heir.name})


static func back_line(d: GameDynasty) -> String:
	var out := waiting(d)
	if out.is_empty():
		return ""
	return text("wait_again", {"town": _town_name(str(d.world.location)), "names": _names(out)})


static func _names(list: Array) -> String:
	var n: Array = list.map(func(e): return str(e.get("name", "")))
	if n.size() <= 1:
		return "".join(n)
	return ", ".join(n.slice(0, n.size() - 1)) + " and " + str(n.back())


# ---------------------------------------------------------------- arriving, paying, sending out

## What the guards of `place` do about the house's dead now the heir has arrived there: under refuse and toll the dead wait outside, in
## any other place they fall in behind the heir again. Appends the line to `msgs`. Nothing at all for a house with no dead. No dice.
static func on_arrive(d: GameDynasty, place: String, msgs: Array) -> void:
	if d.undead.is_empty():
		return
	var st := stance(place)
	var was := waiting(d).size()
	var out := st == "refuse" or st == "toll"
	d.undead_along = false
	for e in d.undead:
		if out:
			e["waiting"] = true
		else:
			e.erase("waiting")
	var line := ""
	if out:
		line = text("arrive_" + st, {"town": _town_name(place), "names": _names(d.undead), "fee": fee(d)})
	elif st == "welcome":
		line = text("arrive_welcome", {"town": _town_name(place)})
	elif was > 0:
		line = text("rejoin", {"h": d.heir.name})
	if line != "":
		msgs.append(line)
		d._say(line)


## What the guards want to let the dead waiting outside through: gold each, scaled by the generation as shop prices are. 0 where the
## stance is not toll.
static func fee(d: GameDynasty) -> int:
	var row: Dictionary = (data()["towns"] as Dictionary).get(str(d.world.location), {})
	if str(row.get("stance", "")) != "toll":
		return 0
	return maxi(1, int(round(float(row.get("fee", 0)) * GameData.enemy_scale(d.gen)))) * waiting(d).size()


## "" when the heir may pay the gate's fee now, else why not.
static func pay_why(d: GameDynasty) -> String:
	if d.state != "life" or d.heir == null or d.battle != null:
		return GameRaiseDead.text("not_now")
	var st := here(d)
	if st == "":
		return text("pay_not_town")
	if waiting(d).is_empty():
		return text("pay_none")
	if st == "refuse":
		return text("pay_refused", {"town": _town_name(str(d.world.location))})
	if st != "toll":
		return text("pay_none")
	if d.heir.gold < fee(d):
		return text("pay_short", {"fee": fee(d)})
	return ""


## Pays the guards: the dead waiting outside come in. Returns the line told, "" when refused (pay_why says why). No dice.
static func pay(d: GameDynasty) -> String:
	if pay_why(d) != "":
		return ""
	var g := fee(d)
	d.heir.gold -= g
	for e in d.undead:
		e.erase("waiting")
	var line := text("paid", {"h": d.heir.name, "fee": g})
	d._say(line)
	return line


## "" when the dead inside may be sent out to wait now, else why not.
static func wait_why(d: GameDynasty) -> String:
	if d.state != "life" or d.heir == null or d.battle != null:
		return GameRaiseDead.text("not_now")
	if here(d) == "":
		return text("pay_not_town")
	if d.undead.size() == waiting(d).size():
		return text("wait_not")
	return ""


## Sends the dead out to wait outside the walls (free). Returns the line told, "" when refused. No dice.
static func leave_outside(d: GameDynasty) -> String:
	if wait_why(d) != "":
		return ""
	for e in d.undead:
		e["waiting"] = true
	var line := text("wait_done")
	d._say(line)
	return line


# ---------------------------------------------------------------- prices

## The shopkeepers' markup for the dead let into the town the heir is in: 1.0 with none inside (so with no dead at all, exactly).
static func price_mult(d: GameDynasty) -> float:
	if d.undead.is_empty() or d.undead_along:
		return 1.0
	var row: Dictionary = (data()["towns"] as Dictionary).get(str(d.world.location), {})
	if row.is_empty():
		return 1.0
	var inside := d.undead.size() - waiting(d).size()
	if inside <= 0:
		return 1.0
	return 1.0 + minf(float((data()["settings"] as Dictionary)["price_cap"]), float(row.get("price", 0.0)) * float(inside))


# ---------------------------------------------------------------- talk

## One more thing a person of a town says while the house has dead (GameTalk.talk): a gate guard's word, or townsfolk's now and then
## (`folk_percent`). "" with no dead, or in a place with no stance. A pure function of the seed, the person and the day.
static func say(d: GameDynasty, who: Dictionary, base_hash: int) -> String:
	if d.undead.is_empty():
		return ""
	var st := here(d)
	if st == "":
		return ""
	var gate := str(who.get("gate", "")) != "" or str(who.get("job_id", "")) == "gate_guard"
	if not gate and _h([base_hash, "folk"]) % 100 >= int((data()["settings"] as Dictionary)["folk_percent"]):
		return ""
	var out := not waiting(d).is_empty()
	var key := ("gate_" if gate else "folk_") + (st if st != "toll" else ("toll_out" if out else "toll_in"))
	if st == "refuse" and not gate and not out:
		return ""
	var lines: Array = data()["talk"][key]
	return str(lines[_h([base_hash, "undead", key]) % lines.size()]).format({"heir": d.heir.name, "town": _town_name(str(d.world.location)), "fee": fee(d) if out else 0})


## The choices a gate guard adds while the dead wait outside for the toll: [{id, label}].
static func talk_choices(d: GameDynasty, who: Dictionary) -> Array:
	if str(who.get("gate", "")) == "" and str(who.get("job_id", "")) != "gate_guard":
		return []
	if here(d) != "toll" or waiting(d).is_empty():
		return []
	return [{"id": "undead_pay", "label": text("talk_pay")}]


## The guard's answer to paying: {ok, text, bare}.
static func talk_reply(d: GameDynasty, who: Dictionary) -> Dictionary:
	var line := pay(d)
	var bare := text("talk_paid") if line != "" else (text("talk_none") if waiting(d).is_empty() else pay_why(d))
	return {"ok": true, "text": (line + " " + bare) if line != "" else bare, "bare": bare}


# ---------------------------------------------------------------- data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "towns", "text", "talk"]:
		if not dat.has(k):
			return ["undead_welcome.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	if float(s.get("price_cap", -1.0)) < 0.0 or float(s.get("price_cap", 9.0)) > 1.0:
		bad.append("undead_welcome.json: price_cap is from 0 to 1")
	if int(s.get("folk_percent", -1)) < 0 or int(s.get("folk_percent", 101)) > 100:
		bad.append("undead_welcome.json: folk_percent is from 0 to 100")
	for place in dat["towns"]:
		var row: Dictionary = dat["towns"][place]
		if GameWorld.place(str(place)).is_empty() or str(GameWorld.place(str(place)).get("type", "")) != "town":
			bad.append("undead_welcome.json: '%s' is not a town" % place)
		if str(row.get("stance", "")) not in STANCES:
			bad.append("undead_welcome.json: %s's stance must be one of %s" % [place, str(STANCES)])
		if str(row.get("stance", "")) == "toll" and int(row.get("fee", 0)) < 1:
			bad.append("undead_welcome.json: %s's toll needs a fee of at least 1" % place)
		if float(row.get("price", 0.0)) < 0.0 or float(row.get("price", 0.0)) > 0.5:
			bad.append("undead_welcome.json: %s's price is from 0 to 0.5" % place)
	for k in TEXT:
		if not dat["text"].has(k):
			bad.append("undead_welcome.json: text.%s is missing" % k)
			continue
		for blank in TEXT[k]:
			if not str(dat["text"][k]).contains("{%s}" % blank):
				bad.append("undead_welcome.json: text.%s must fill {%s}" % [k, blank])
	for k in TALK:
		if typeof(dat["talk"].get(k)) != TYPE_ARRAY or (dat["talk"][k] as Array).is_empty():
			bad.append("undead_welcome.json: talk.%s needs at least one line" % k)
			continue
		for line in dat["talk"][k]:
			for blank in TALK[k]:
				if not str(line).contains("{%s}" % blank):
					bad.append("undead_welcome.json: talk.%s must fill {%s}" % [k, blank])
	bad.append_array(GameDeadWalk.validate())
	return bad
