## Batch B of the roadmap's sixty (items 108-115; data/game/estate.json):
##   108 family businesses: a smithy, an inn or a caravan company founded in a town, earning each year by its level and the heir's
##       management (or a manager kept on), a share reinvested toward the next level; a bad year (keyed dice) costs a level or the business;
##   109 the family's own caravans: gold sent as goods from a town to another, back in a year or two with profit or loss; bandits on the
##       road (keyed dice), less likely with the destination's faction standing, a guard hired or a guard captain;
##   110 servants and staff: a cook, a steward and a guard captain, each with a keyed trait and loyalty that rises when paid and falls when
##       not; they serve heir after heir and leave when loyalty runs low;
##   111 gardens and orchards: slow crops that take many years to bear, then yield gold yearly; untended they grow slowly;
##   112 the family vault: gold that earns interest and passes whole to the next heir less a vault tax;
##   113 wills: the heir's shares for the other children; at succession a fair share costs gold and soothes the passed-over, less embitters;
##   114 market prices that move: a per-town price index (GameSaga.mult "price_mult") drifting on keyed dice and with the family's trade;
##   115 house decoration: comfort (eases strain) and prestige (a mate more often from a great house, GameMatches.house_of).
## All of it lives in GameDynasty.saga.estate (saved only when set) and starts from a choice on the Estate panel; every roll is on keyed
## dice. A house without it (and the autopilot, and the golden digests) plays exactly as before: each hook returns at once, multiplies by 1.
class_name GameEstate
extends RefCounted

const PATH := "res://data/game/estate.json"
const ROLES := ["cook", "steward", "guard_captain"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "estate"] + parts)
	return r


static func _busy(d: GameDynasty) -> bool:
	return d.state != "life" or d.heir == null or d.battle != null or d.has_pending_event()


static func _scale(d: GameDynasty) -> float:
	return GameData.enemy_scale(d.gen)


static func _gold(d: GameDynasty, base: Variant) -> int:
	return int(round(float(base) * _scale(d)))


static func _pct(f: float) -> String:
	return GameText.num(int(round(f * 100.0)))


static func _place_name(id: String) -> String:
	return str(GameWorld.place(id).get("name", id))


static func _say_all(d: GameDynasty, lines: Array) -> void:
	for l in lines:
		if str(l) != "":
			d._say(str(l))


static func _ok(d: GameDynasty, line: String) -> Dictionary:
	d._say(line)
	return {"ok": true, "message": line}


static func _no(why: String) -> Dictionary:
	return {"ok": false, "message": why}


## The house's estate (empty for a house that never opened one).
static func estate(d: GameDynasty) -> Dictionary:
	var v: Variant = d.saga.get("estate", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _e(d: GameDynasty) -> Dictionary:
	if typeof(d.saga.get("estate")) != TYPE_DICTIONARY:
		d.saga["estate"] = {}
	return d.saga["estate"]


static func _list(d: GameDynasty, key: String) -> Array:
	var v: Variant = estate(d).get(key, [])
	return v if typeof(v) == TYPE_ARRAY else []


static func _dict(d: GameDynasty, key: String) -> Dictionary:
	var v: Variant = estate(d).get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func in_town(d: GameDynasty) -> bool:
	return d.world.location in GameTown.towns()


static func home(_d: GameDynasty = null) -> String:
	return str(GameData.world["start"])


# ---------------------------------------------------------------- 108 family businesses

static func business(d: GameDynasty, kind: String) -> Dictionary:
	for b in _list(d, "businesses"):
		if str(b["kind"]) == kind:
			return b
	return {}


static func manage_mult(d: GameDynasty) -> float:
	var b: Dictionary = data()["businesses"]
	return clampf(float(b["mgmt_base"]) + float(b["mgmt_per_level"]) * float(d.heir.level - d.gen * 2), float(b["mgmt_min"]), float(b["mgmt_max"]))


## What a business would earn in a plain year, before luck and reinvestment.
static func business_income(d: GameDynasty, b: Dictionary) -> int:
	var def: Dictionary = data()["businesses"]["kinds"][str(b["kind"])]
	var m := float(data()["businesses"]["manager_mult"]) if bool(b.get("manager", false)) else manage_mult(d)
	m *= 1.0 + float(data()["staff"]["steward_bonus"]) * staff_effect(d, "steward")
	return int(round(float(def["income"]) * float(b["level"]) * m * _scale(d)))


static func upgrade_cost(d: GameDynasty, b: Dictionary) -> int:
	return _gold(d, float(data()["businesses"]["upgrade_cost"]) * float(b["level"]))


static func found_error(d: GameDynasty, kind: String) -> String:
	if _busy(d) or not data()["businesses"]["kinds"].has(kind):
		return text("busy")
	if not business(d, kind).is_empty():
		return text("biz_have")
	if not in_town(d):
		return text("not_town")
	if d.heir.gold < _gold(d, data()["businesses"]["kinds"][kind]["found"]):
		return text("no_gold")
	return ""


static func found(d: GameDynasty, kind: String) -> Dictionary:
	var why := found_error(d, kind)
	if why != "":
		return _no(why)
	var def: Dictionary = data()["businesses"]["kinds"][kind]
	d.heir.gold -= _gold(d, def["found"])
	var list := _list(d, "businesses")
	list.append({"kind": kind, "town": d.world.location, "level": 1, "reinvest": 0.0, "manager": false, "chest": 0})
	_e(d)["businesses"] = list
	return _ok(d, text("biz_founded", {"heir": d.heir.name, "name": def["name"], "town": _place_name(d.world.location)}))


static func upgrade_error(d: GameDynasty, kind: String) -> String:
	var b := business(d, kind)
	if _busy(d) or b.is_empty():
		return text("busy")
	if int(b["level"]) >= int(data()["businesses"]["max_level"]):
		return text("biz_max")
	if d.heir.gold < upgrade_cost(d, b):
		return text("no_gold")
	return ""


static func upgrade(d: GameDynasty, kind: String) -> Dictionary:
	var why := upgrade_error(d, kind)
	if why != "":
		return _no(why)
	var b := business(d, kind)
	d.heir.gold -= upgrade_cost(d, b)
	b["level"] = int(b["level"]) + 1
	return _ok(d, text("biz_upgraded", {"name": data()["businesses"]["kinds"][kind]["name"], "level": GameText.num(int(b["level"]))}))


static func set_reinvest(d: GameDynasty, kind: String, share: float) -> void:
	var b := business(d, kind)
	if not b.is_empty() and data()["businesses"]["reinvest"].any(func(x): return is_equal_approx(float(x), share)):
		b["reinvest"] = share


static func set_manager(d: GameDynasty, kind: String, on: bool) -> void:
	var b := business(d, kind)
	if not b.is_empty():
		b["manager"] = on


static func _businesses_year(d: GameDynasty, y: int, out: Array) -> void:
	var bd: Dictionary = data()["businesses"]
	var kept: Array = []
	for b in _list(d, "businesses"):
		var def: Dictionary = bd["kinds"][str(b["kind"])]
		var r := _dice(d, ["business", str(b["kind"]), y])
		var fail := float(def["fail"]) * (float(bd["manager_fail_mult"]) if bool(b["manager"]) else 1.0)
		if bool(b["manager"]):
			d.heir.gold -= mini(d.heir.gold, _gold(d, bd["manager_wage"]))
		if r.randf() < fail:
			b["level"] = int(b["level"]) - 1
			if int(b["level"]) <= 0:
				out.append(text("biz_failed", {"name": def["name"]}))
				continue
			out.append(text("biz_bad", {"name": def["name"], "level": GameText.num(int(b["level"]))}))
		else:
			var luck: Array = bd["luck"]
			var gold := int(round(float(business_income(d, b)) * r.randf_range(float(luck[0]), float(luck[1]))))
			var keep := int(round(float(gold) * float(b["reinvest"])))
			d.heir.gold += gold - keep
			if gold - keep > 0:
				out.append(text("biz_paid", {"name": def["name"], "gold": GameText.num(gold - keep)}))
			b["chest"] = int(b["chest"]) + keep
			if int(b["level"]) < int(bd["max_level"]) and int(b["chest"]) >= upgrade_cost(d, b):
				b["chest"] = int(b["chest"]) - upgrade_cost(d, b)
				b["level"] = int(b["level"]) + 1
				out.append(text("biz_grew", {"name": def["name"], "level": GameText.num(int(b["level"]))}))
		kept.append(b)
	_e(d)["businesses"] = kept


# ---------------------------------------------------------------- 109 trade caravans

## The chance bandits fall on a caravan to `to` (guarded or not).
static func caravan_risk(d: GameDynasty, to: String, guard: bool) -> float:
	var c: Dictionary = data()["caravans"]
	var risk := float(c["bandits"])
	var f := str(GameFactions.data().get("towns", {}).get(to, ""))
	if f != "":
		risk -= float(c["standing_cut"]) * float(GameFactions.standing(d, f)) / 100.0
	if guard:
		risk -= float(c["guard_cut"])
	risk -= float(data()["staff"]["captain_risk_cut"]) * staff_effect(d, "guard_captain")
	return clampf(risk, float(c["min_risk"]), 1.0)


static func caravan_gold(d: GameDynasty) -> int:
	return maxi(_gold(d, data()["caravans"]["min_gold"]), int(d.heir.gold / 4))


static func caravan_error(d: GameDynasty, to: String, guard: bool) -> String:
	if _busy(d) or to not in GameTown.towns() or to == d.world.location:
		return text("busy")
	if not in_town(d):
		return text("not_town")
	if _list(d, "caravans").size() >= int(data()["caravans"]["max_out"]):
		return text("caravan_full")
	var gold := caravan_gold(d)
	if d.heir.gold < gold + (guard_fee(gold) if guard else 0):
		return text("no_gold")
	return ""


static func guard_fee(gold: int) -> int:
	return int(ceil(float(gold) * float(data()["caravans"]["guard_fee"])))


static func send_caravan(d: GameDynasty, to: String, guard: bool) -> Dictionary:
	var why := caravan_error(d, to, guard)
	if why != "":
		return _no(why)
	var c: Dictionary = data()["caravans"]
	var gold := caravan_gold(d)
	d.heir.gold -= gold + (guard_fee(gold) if guard else 0)
	var list := _list(d, "caravans")
	var yrs: Array = c["years"]
	var r := _dice(d, ["caravan_years", d.world.location, to, int(floor(d.world.year)), list.size()])
	var due := int(floor(d.world.year)) + r.randi_range(int(yrs[0]), int(yrs[1]))
	list.append({"from": d.world.location, "to": to, "gold": gold, "due": due, "guard": guard, "set": GameTraffic.now(d)})   # `set`: the day it set out (GameTraffic shows it on the road)
	_e(d)["caravans"] = list
	return _ok(d, text("caravan_sent", {"gold": GameText.num(gold), "to": _place_name(to)}))


## Whether bandits will fall on the `i`-th caravan in the year it is due: the very roll `_caravans_year` makes then (its number among those
## still out in that year), read ahead. A rescued one (GameTraffic.help) is safe, unless the bare roll is asked for.
static func caravan_doomed(d: GameDynasty, i: int, bare: bool = false) -> bool:
	var list := _list(d, "caravans")
	var cv: Dictionary = list[i]
	if not bare and bool(cv.get("safe", false)):
		return false
	var n := 1
	for k in i:
		if int(list[k]["due"]) >= int(cv["due"]):
			n += 1
	var r := _dice(d, ["caravan", str(cv["from"]), str(cv["to"]), int(cv["due"]), n, int(cv["gold"])])
	r.randf()   # (its profit)
	return r.randf() < caravan_risk(d, str(cv["to"]), bool(cv["guard"]))


static func _caravans_year(d: GameDynasty, y: int, out: Array) -> void:
	var c: Dictionary = data()["caravans"]
	var still: Array = []
	var i := 0
	for cv in _list(d, "caravans"):
		i += 1
		if int(cv["due"]) > y:
			still.append(cv)
			continue
		var r := _dice(d, ["caravan", str(cv["from"]), str(cv["to"]), y, i, int(cv["gold"])])
		var pr: Array = c["profit"]
		var back := float(cv["gold"]) * r.randf_range(float(pr[0]), float(pr[1])) * market_index(d, str(cv["to"])) / market_index(d, str(cv["from"]))
		var robbed := r.randf() < caravan_risk(d, str(cv["to"]), bool(cv["guard"])) and not bool(cv.get("safe", false))   # (the heir drove the bandits off: GameTraffic)
		if robbed:
			var ls: Array = c["loss"]
			back *= 1.0 - r.randf_range(float(ls[0]), float(ls[1]))
		var gold := maxi(0, int(round(back)))
		d.heir.gold += gold
		_trade(d, str(cv["to"]), -1)   # the goods sold there drop its prices, a little
		out.append(text("caravan_robbed" if robbed else "caravan_back", {"to": _place_name(str(cv["to"])), "gold": GameText.num(gold)}))
	_e(d)["caravans"] = still


# ---------------------------------------------------------------- 110 servants and staff

static func servant(d: GameDynasty, role: String) -> Dictionary:
	var v: Variant = _dict(d, "staff").get(role, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


## How strongly a servant in `role` works: their trait's effect, 0 with none.
static func staff_effect(d: GameDynasty, role: String) -> float:
	var s := servant(d, role)
	if s.is_empty():
		return 0.0
	return float(data()["staff"]["traits"][str(s["trait"])]["effect"])


static func wage(d: GameDynasty, role: String, trait_id: String = "steady") -> int:
	return _gold(d, float(data()["staff"]["roles"][role]["wage"]) * float(data()["staff"]["traits"][trait_id]["wage"]))


static func hire_error(d: GameDynasty, role: String) -> String:
	if _busy(d) or role not in ROLES or not servant(d, role).is_empty():
		return text("busy")
	if d.heir.gold < _gold(d, data()["staff"]["roles"][role]["hire"]):
		return text("no_gold")
	return ""


## Who would answer if the house hired a `role` now (pure: keyed on the seed, role, generation and how many were hired before).
static func candidate(d: GameDynasty, role: String) -> Dictionary:
	var sd: Dictionary = data()["staff"]
	var r := _dice(d, ["hire", role, d.gen, int(_dict(d, "hired").get(role, 0))])
	var names: Array = sd["names"]
	var traits: Array = sd["traits"].keys()
	traits.sort()
	return {"name": str(names[r.randi() % names.size()]), "trait": str(traits[r.randi() % traits.size()])}


static func hire(d: GameDynasty, role: String) -> Dictionary:
	var why := hire_error(d, role)
	if why != "":
		return _no(why)
	var sd: Dictionary = data()["staff"]
	var who := candidate(d, role)
	d.heir.gold -= _gold(d, sd["roles"][role]["hire"])
	var staff := _dict(d, "staff")
	staff[role] = {"name": who["name"], "trait": who["trait"], "loyalty": int(sd["loyalty_start"]), "heirs": 1}
	_e(d)["staff"] = staff
	var hired := _dict(d, "hired")
	hired[role] = int(hired.get(role, 0)) + 1
	_e(d)["hired"] = hired
	return _ok(d, text("staff_hired", {"name": who["name"], "role": str(sd["roles"][role]["name"]).to_lower()}))


static func dismiss(d: GameDynasty, role: String) -> Dictionary:
	var s := servant(d, role)
	if _busy(d) or s.is_empty():
		return _no(text("busy"))
	_dict(d, "staff").erase(role)
	return _ok(d, text("staff_dismissed", {"name": s["name"], "role": str(data()["staff"]["roles"][role]["name"]).to_lower()}))


static func _staff_year(d: GameDynasty, out: Array) -> void:
	var sd: Dictionary = data()["staff"]
	var staff := _dict(d, "staff")
	for role in ROLES:
		if not staff.has(role):
			continue
		var s: Dictionary = staff[role]
		var t: Dictionary = sd["traits"][str(s["trait"])]
		var role_name := str(sd["roles"][role]["name"]).to_lower()
		var w := wage(d, role, str(s["trait"]))
		if d.heir.gold >= w:
			d.heir.gold -= w
			s["loyalty"] = mini(100, int(s["loyalty"]) + int(round(float(sd["loyalty_paid"]) * float(t["loyal"]))))
		else:
			s["loyalty"] = int(s["loyalty"]) + int(sd["loyalty_unpaid"])
			out.append(text("staff_unpaid", {"name": s["name"], "role": role_name}))
		if int(s["loyalty"]) < int(sd["leave_below"]):
			staff.erase(role)
			out.append(text("staff_left", {"name": s["name"], "role": role_name}))
			continue
		if role == "cook" and float(d.heir.life.get("strain", 0.0)) > 0.0:
			GameLife._ease(d.heir, float(sd["cook_ease"]) * float(t["effect"]))
			out.append(text("staff_cook", {"name": s["name"], "heir": d.heir.name}))


# ---------------------------------------------------------------- 111 gardens and orchards

static func plant_error(d: GameDynasty, kind: String) -> String:
	if _busy(d) or not data()["gardens"]["kinds"].has(kind):
		return text("busy")
	if _list(d, "gardens").size() >= int(data()["gardens"]["max"]):
		return text("garden_full")
	if d.world.location != home():
		return text("garden_home")
	if d.heir.gold < _gold(d, data()["gardens"]["kinds"][kind]["cost"]):
		return text("no_gold")
	return ""


static func plant(d: GameDynasty, kind: String) -> Dictionary:
	var why := plant_error(d, kind)
	if why != "":
		return _no(why)
	var def: Dictionary = data()["gardens"]["kinds"][kind]
	d.heir.gold -= _gold(d, def["cost"])
	var list := _list(d, "gardens")
	list.append({"kind": kind, "grown": 0.0})
	_e(d)["gardens"] = list
	return _ok(d, text("garden_planted", {"heir": d.heir.name, "name": str(def["name"]).to_lower()}))


static func _gardens_year(d: GameDynasty, out: Array) -> void:
	var gd: Dictionary = data()["gardens"]
	for g in _list(d, "gardens"):
		var def: Dictionary = gd["kinds"][str(g["kind"])]
		var tend := _gold(d, def["tend"])
		var tended := d.heir.gold >= tend
		var nm := str(def["name"]).to_lower()
		if tended:
			d.heir.gold -= tend
		else:
			out.append(text("garden_neglect", {"name": nm}))
		var was_ripe := float(g["grown"]) >= float(def["mature"])
		if was_ripe:
			var gold := int(round(float(_gold(d, def["yield"])) * (1.0 if tended else float(gd["neglect_yield"]))))
			d.heir.gold += gold
			out.append(text("garden_yield", {"name": nm, "gold": GameText.num(gold)}))
		else:
			g["grown"] = minf(float(def["mature"]), float(g["grown"]) + (1.0 if tended else float(gd["neglect_growth"])))
			if float(g["grown"]) >= float(def["mature"]):
				out.append(text("garden_ripened", {"name": nm}))


# ---------------------------------------------------------------- 112 the family vault

static func vault(d: GameDynasty) -> int:
	return int(estate(d).get("vault", 0))


static func vault_error(d: GameDynasty) -> String:
	if _busy(d):
		return text("busy")
	if d.world.location != home() and not d.world.has_service(str(data()["vault"]["service"])):
		return text("vault_where")
	return ""


static func deposit(d: GameDynasty, gold: int) -> Dictionary:
	var why := vault_error(d)
	if why != "":
		return _no(why)
	if gold <= 0 or d.heir.gold < gold:
		return _no(text("no_gold"))
	d.heir.gold -= gold
	_e(d)["vault"] = vault(d) + gold
	return _ok(d, text("vault_in", {"heir": d.heir.name, "gold": GameText.num(gold)}))


static func withdraw(d: GameDynasty, gold: int) -> Dictionary:
	var why := vault_error(d)
	if why != "":
		return _no(why)
	if gold <= 0 or vault(d) < gold:
		return _no(text("vault_empty"))
	d.heir.gold += gold
	_e(d)["vault"] = vault(d) - gold
	return _ok(d, text("vault_out", {"heir": d.heir.name, "gold": GameText.num(gold)}))


# ---------------------------------------------------------------- 113 wills

static func will_share(d: GameDynasty) -> float:
	var w := _dict(d, "will")
	return float(w.get("share", -1.0)) if not w.is_empty() else -1.0


static func make_will(d: GameDynasty, share: float) -> Dictionary:
	if _busy(d) or not data()["wills"]["shares"].any(func(x): return is_equal_approx(float(x), share)):
		return _no(text("busy"))
	_e(d)["will"] = {"share": share}
	return _ok(d, text("will_made", {"heir": d.heir.name, "pct": _pct(share)}))


## At succession (from on_succession), the parent's will divides the gold: the other children's share is taken from the new heir's
## inheritance; a share below the fair one raises the grudge of each child passed over now, a fair or larger share lowers it.
static func _read_will(d: GameDynasty, c: GameHeir, out: Array) -> void:
	var share := will_share(d)
	_e(d).erase("will")
	if share < 0.0:
		return
	var others := 0
	for x in d.candidates:
		if x != c and GameGrudges.is_child(x):
			others += 1
	if others == 0:
		return
	var wd: Dictionary = data()["wills"]
	var paid := int(floor(float(c.gold) * share))
	if paid > 0:
		c.gold -= paid
		out.append(text("will_paid", {"gold": GameText.num(paid)}))
	var delta := (float(wd["fair"]) - share) * float(wd["grudge_per_share"])
	var touched := false
	for r in d.rivals:
		if int(r["gen"]) == d.gen:
			r["grudge"] = snappedf(clampf(float(r["grudge"]) + delta, 0.0, GameHall.setting("grudge_max")), 0.001)
			touched = true
	if touched and not is_zero_approx(delta):
		out.append(text("will_bitter" if delta > 0.0 else "will_soothed"))


# ---------------------------------------------------------------- 114 market prices

static func market_open(d: GameDynasty) -> bool:
	var m := _dict(d, "market")
	return typeof(m.get("open")) == TYPE_BOOL and bool(m["open"])


static func market_index(d: GameDynasty, town: String) -> float:
	if not market_open(d):
		return 1.0
	var idx: Variant = _dict(d, "market").get("idx", {})
	return float(idx.get(town, 1.0)) if typeof(idx) == TYPE_DICTIONARY else 1.0


static func open_market(d: GameDynasty) -> Dictionary:
	if _busy(d) or market_open(d):
		return _no(text("busy"))
	var idx := {}
	for t in GameTown.towns():
		idx[t] = 1.0
	_e(d)["market"] = {"open": true, "idx": idx, "goods": 0}
	return _ok(d, text("market_opened"))


static func _trade(d: GameDynasty, town: String, way: int) -> void:
	if not market_open(d) or town not in GameTown.towns():
		return
	var md: Dictionary = data()["market"]
	var idx: Dictionary = _dict(d, "market")["idx"]
	idx[town] = clampf(float(idx.get(town, 1.0)) + float(way) * float(md["trade_step"]), float(md["min"]), float(md["max"]))


static func goods(d: GameDynasty) -> int:
	return int(_dict(d, "market").get("goods", 0))


static func lot_price(d: GameDynasty, selling: bool) -> int:
	var md: Dictionary = data()["market"]
	return int(round(float(_gold(d, md["lot_price"])) * market_index(d, d.world.location) * (float(md["sell_share"]) if selling else 1.0)))


static func trade_error(d: GameDynasty, selling: bool) -> String:
	if _busy(d) or not market_open(d):
		return text("busy")
	if not in_town(d):
		return text("not_town")
	if selling and goods(d) <= 0:
		return text("market_none")
	if not selling and goods(d) >= int(data()["market"]["max_goods"]):
		return text("market_full")
	if not selling and d.heir.gold < lot_price(d, false):
		return text("no_gold")
	return ""


static func buy_goods(d: GameDynasty) -> Dictionary:
	var why := trade_error(d, false)
	if why != "":
		return _no(why)
	var p := lot_price(d, false)
	d.heir.gold -= p
	_dict(d, "market")["goods"] = goods(d) + 1
	_trade(d, d.world.location, 1)
	return _ok(d, text("market_bought", {"heir": d.heir.name, "gold": GameText.num(p)}))


static func sell_goods(d: GameDynasty) -> Dictionary:
	var why := trade_error(d, true)
	if why != "":
		return _no(why)
	var p := lot_price(d, true)
	d.heir.gold += p
	_dict(d, "market")["goods"] = goods(d) - 1
	_trade(d, d.world.location, -1)
	return _ok(d, text("market_sold", {"heir": d.heir.name, "gold": GameText.num(p)}))


static func _market_year(d: GameDynasty, y: int) -> void:
	if not market_open(d):
		return
	var md: Dictionary = data()["market"]
	var idx: Dictionary = _dict(d, "market")["idx"]
	for t in GameTown.towns():
		var r := _dice(d, ["market", t, y])
		var v := float(idx.get(t, 1.0))
		v *= 1.0 + r.randf_range(-float(md["drift"]), float(md["drift"]))
		v += (1.0 - v) * float(md["revert"])
		idx[t] = snappedf(clampf(v, float(md["min"]), float(md["max"])), 0.001)


# ---------------------------------------------------------------- 115 house decoration

static func decor(d: GameDynasty) -> Array:
	return _list(d, "decor")


static func comfort(d: GameDynasty) -> float:
	var n := 0.0
	for id in decor(d):
		n += float(data()["decor"]["items"][str(id)]["comfort"])
	return n


## The house's prestige: added to the chance a mate comes from a great house (GameMatches.house_of); exactly 0 with no decor.
static func prestige(d: GameDynasty) -> float:
	var list := decor(d)
	if list.is_empty():
		return 0.0
	var n := 0.0
	for id in list:
		n += float(data()["decor"]["items"][str(id)]["prestige"])
	return minf(n, float(data()["decor"]["max_prestige"]))


static func decor_error(d: GameDynasty, id: String) -> String:
	if _busy(d) or not data()["decor"]["items"].has(id):
		return text("busy")
	if id in decor(d):
		return text("decor_have")
	if d.heir.gold < _gold(d, data()["decor"]["items"][id]["cost"]):
		return text("no_gold")
	return ""


static func buy_decor(d: GameDynasty, id: String) -> Dictionary:
	var why := decor_error(d, id)
	if why != "":
		return _no(why)
	var def: Dictionary = data()["decor"]["items"][id]
	d.heir.gold -= _gold(d, def["cost"])
	var list := decor(d)
	list.append(id)
	_e(d)["decor"] = list
	return _ok(d, text("decor_bought", {"heir": d.heir.name, "name": str(def["name"]).to_lower()}))


# ---------------------------------------------------------------- the multiplier (GameSaga.mult asks)

## The estate's share of a number the rules already have: "price_mult" (the market ledger's index of the town the heir is in) and
## "loss_mult" (what raids and sieges take, cut by a guard captain). Exactly 1.0 for a house with no estate, or none of these.
static func mult(d: GameDynasty, key: String) -> float:
	if not d.saga.has("estate"):
		return 1.0
	if key == "price_mult" and market_open(d) and d.world != null:
		return market_index(d, d.world.location)
	if key == "loss_mult" and not servant(d, "guard_captain").is_empty():
		return maxf(0.0, 1.0 - float(data()["staff"]["captain_loss_cut"]) * staff_effect(d, "guard_captain"))
	return 1.0


# ---------------------------------------------------------------- hooks

## Each whole year the clock crosses: staff are paid (or not), gardens grow or bear, businesses earn, caravans come home, the vault
## earns, prices drift, decor eases strain. Returns at once for a house with no estate.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if d.saga.is_empty() or not d.saga.has("estate") or d.state != "life" or d.heir == null or years <= 0.0:
		return
	var told: Array = []
	var end := d.world.year
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		_staff_year(d, told)
		_gardens_year(d, told)
		_businesses_year(d, y, told)
		_caravans_year(d, y, told)
		if vault(d) > 0:
			var gain := int(floor(float(vault(d)) * float(data()["vault"]["interest"])))
			if gain > 0:
				_e(d)["vault"] = vault(d) + gain
				told.append(text("vault_interest", {"gold": GameText.num(gain)}))
		_market_year(d, y)
		if comfort(d) > 0.0:
			GameLife._ease(d.heir, comfort(d))
	for m in told:
		msgs.append(m)
		d._say(m)


## The new heir `c` takes over (from GameDynasty.choose_heir, before `candidates` is cleared): the will is read, the vault passes
## less its tax, and the staff serve a new master.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	if not d.saga.has("estate"):
		return
	var out: Array = []
	_read_will(d, c, out)
	if vault(d) > 0:
		var tax := int(ceil(float(vault(d)) * float(data()["vault"]["tax"])))
		_e(d)["vault"] = vault(d) - tax
		out.append(text("vault_taxed", {"heir": c.name, "gold": GameText.num(tax)}))
	var sd: Dictionary = data()["staff"]
	var staff := _dict(d, "staff")
	for role in ROLES:
		if staff.has(role):
			var s: Dictionary = staff[role]
			s["heirs"] = int(s["heirs"]) + 1
			s["loyalty"] = int(s["loyalty"]) + int(sd["loyalty_succession"])
			if int(s["loyalty"]) < int(sd["leave_below"]):
				staff.erase(role)
				out.append(text("staff_left", {"name": s["name"], "role": str(sd["roles"][role]["name"]).to_lower()}))
	for l in out:
		msgs.append(l)
		d._say(l)


# ---------------------------------------------------------------- saving

static func _num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func load_into(v: Dictionary, out: Dictionary) -> void:
	var ev: Variant = v.get("estate")
	if typeof(ev) != TYPE_DICTIONARY:
		return
	var e: Dictionary = ev
	var dd := data()
	var clean := {}
	var towns := GameTown.towns()
	if typeof(e.get("businesses")) == TYPE_ARRAY:
		var list: Array = []
		for b in e["businesses"]:
			if typeof(b) == TYPE_DICTIONARY and dd["businesses"]["kinds"].has(str(b.get("kind", ""))) and str(b.get("town", "")) in towns and _num(b.get("level")) \
					and list.all(func(x): return str(x["kind"]) != str(b["kind"])):
				var share := float(b.get("reinvest", 0.0)) if _num(b.get("reinvest")) else 0.0
				if not dd["businesses"]["reinvest"].any(func(x): return is_equal_approx(float(x), share)):
					share = 0.0
				list.append({"kind": str(b["kind"]), "town": str(b["town"]), "level": clampi(int(b["level"]), 1, int(dd["businesses"]["max_level"])), "reinvest": share,
					"manager": typeof(b.get("manager")) == TYPE_BOOL and b["manager"], "chest": maxi(0, int(b["chest"])) if _num(b.get("chest")) else 0})
		if not list.is_empty():
			clean["businesses"] = list
	if typeof(e.get("caravans")) == TYPE_ARRAY:
		var list2: Array = []
		for cv in e["caravans"]:
			if typeof(cv) == TYPE_DICTIONARY and str(cv.get("from", "")) in towns and str(cv.get("to", "")) in towns and _num(cv.get("gold")) and _num(cv.get("due")) and int(cv["gold"]) > 0:
				var kept := {"from": str(cv["from"]), "to": str(cv["to"]), "gold": int(cv["gold"]), "due": int(cv["due"]), "guard": typeof(cv.get("guard")) == TYPE_BOOL and cv["guard"]}
				if _num(cv.get("set")) and float(cv["set"]) >= 0.0 and float(cv["set"]) <= float(kept["due"]) + 1.0:   # (none in saves from before: GameTraffic takes the longest trip)
					kept["set"] = float(cv["set"])
				if typeof(cv.get("safe")) == TYPE_BOOL and cv["safe"]:
					kept["safe"] = true
				list2.append(kept)
		if not list2.is_empty():
			clean["caravans"] = list2.slice(0, int(dd["caravans"]["max_out"]))
	if typeof(e.get("staff")) == TYPE_DICTIONARY:
		var staff := {}
		for role in ROLES:
			var s: Variant = e["staff"].get(role)
			if typeof(s) == TYPE_DICTIONARY and typeof(s.get("name")) == TYPE_STRING and dd["staff"]["traits"].has(str(s.get("trait", ""))) and _num(s.get("loyalty")):
				staff[role] = {"name": s["name"], "trait": str(s["trait"]), "loyalty": clampi(int(s["loyalty"]), 0, 100), "heirs": maxi(1, int(s["heirs"])) if _num(s.get("heirs")) else 1}
		if not staff.is_empty():
			clean["staff"] = staff
	if typeof(e.get("hired")) == TYPE_DICTIONARY:
		var hired := {}
		for role in ROLES:
			if _num(e["hired"].get(role)) and int(e["hired"][role]) > 0:
				hired[role] = int(e["hired"][role])
		if not hired.is_empty():
			clean["hired"] = hired
	if typeof(e.get("gardens")) == TYPE_ARRAY:
		var list3: Array = []
		for g in e["gardens"]:
			if typeof(g) == TYPE_DICTIONARY and dd["gardens"]["kinds"].has(str(g.get("kind", ""))) and _num(g.get("grown")):
				list3.append({"kind": str(g["kind"]), "grown": clampf(float(g["grown"]), 0.0, float(dd["gardens"]["kinds"][str(g["kind"])]["mature"]))})
		if not list3.is_empty():
			clean["gardens"] = list3.slice(0, int(dd["gardens"]["max"]))
	if _num(e.get("vault")) and int(e["vault"]) > 0:
		clean["vault"] = int(e["vault"])
	var w: Variant = e.get("will")
	if typeof(w) == TYPE_DICTIONARY and _num(w.get("share")) and dd["wills"]["shares"].any(func(x): return is_equal_approx(float(x), float(w["share"]))):
		clean["will"] = {"share": float(w["share"])}
	var m: Variant = e.get("market")
	if typeof(m) == TYPE_DICTIONARY and typeof(m.get("open")) == TYPE_BOOL and m["open"]:
		var idx := {}
		var raw: Variant = m.get("idx", {})
		for t in towns:
			var x: Variant = raw.get(t) if typeof(raw) == TYPE_DICTIONARY else null
			idx[t] = clampf(float(x), float(dd["market"]["min"]), float(dd["market"]["max"])) if _num(x) else 1.0
		clean["market"] = {"open": true, "idx": idx, "goods": clampi(int(m["goods"]), 0, int(dd["market"]["max_goods"])) if _num(m.get("goods")) else 0}
	if typeof(e.get("decor")) == TYPE_ARRAY:
		var list4: Array = []
		for id in e["decor"]:
			if typeof(id) == TYPE_STRING and dd["decor"]["items"].has(id) and id not in list4:
				list4.append(id)
		if not list4.is_empty():
			clean["decor"] = list4
	if not clean.is_empty():
		out["estate"] = clean


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["businesses", "caravans", "staff", "gardens", "vault", "wills", "market", "decor", "text"]:
		if not d.has(k):
			out.append("estate.json has no %s" % k)
	if not out.is_empty():
		return out
	for k in d["businesses"]["kinds"]:
		var b: Dictionary = d["businesses"]["kinds"][k]
		if float(b["found"]) <= 0.0 or float(b["income"]) <= 0.0 or float(b["fail"]) < 0.0 or float(b["fail"]) >= 1.0:
			out.append("business %s needs a price, an income and a failure chance below 1" % k)
	for role in ROLES:
		if not d["staff"]["roles"].has(role):
			out.append("staff role %s is missing" % role)
	if not d["staff"]["traits"].has("steady"):
		out.append("staff traits need 'steady'")
	for k in d["gardens"]["kinds"]:
		if float(d["gardens"]["kinds"][k]["mature"]) <= 0.0:
			out.append("garden %s needs years to mature" % k)
	var shares: Array = d["wills"]["shares"]
	if not shares.any(func(x): return is_equal_approx(float(x), float(d["wills"]["fair"]))):
		out.append("the fair share must be one of the will's shares")
	var m: Dictionary = d["market"]
	if not (float(m["min"]) < 1.0 and float(m["max"]) > 1.0):
		out.append("the market's bounds must hold 1")
	var bank := false
	for p in GameData.world["locations"]:
		if str(d["vault"]["service"]) in p.get("services", []):
			bank = true
	if not bank:
		out.append("no town has the vault's service %s" % d["vault"]["service"])
	return out
