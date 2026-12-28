## Batch B of the roadmap's sixty (items 108-115; data/game/estate.json):
##   108 family businesses: smithies, inns and caravan companies founded in the towns, each with its own place and level, earning each year
##       by its level and the heir's management (or a manager kept on), a share reinvested toward the next level; a bad year (keyed dice)
##       costs a level or the business. Of several of a kind in one town the best earns whole and the rest less (`place_mult`); the heir can
##       only watch over so many. Sold, one fetches part of what was put into it (`sale_price`, never more);
##   109 the family's own caravans: gold sent as goods from a town to another, back in a year or two with profit or loss; bandits on the
##       road (keyed dice), less likely with the destination's faction standing, a guard hired or a guard captain;
##   110 servants and staff: a cook, a steward and a guard captain, each with a keyed trait and loyalty that rises when paid and falls when
##       not; they serve heir after heir and leave when loyalty runs low;
##   111 gardens and orchards: slow crops that take many years to bear, then yield gold yearly; untended they grow slowly;
##   112 the family vault: gold that earns interest and passes whole to the next heir less a vault tax;
##   113 wills: the heir's shares for the other children, and things of the house left to one of them by name (`give`): a business, an
##       heirloom, a piece of gear, an animal. At succession a fair share soothes the passed-over, less embitters; what is left to a child
##       who is not the new heir leaves the family for good;
##   114 market prices that move: a per-town price index (GameSaga.mult "price_mult") drifting on keyed dice and with the family's trade;
##   115 house decoration: comfort (eases strain) and prestige (a mate more often from a great house, GameMatches.house_of).
## All of it lives in GameDynasty.saga.estate (saved only when set) and starts from a choice on the Estate panel; every roll is on keyed
## dice. A house without it (and the autopilot, and the golden digests) plays exactly as before: each hook returns at once, multiplies by 1.
class_name GameEstate
extends RefCounted

const PATH := "res://data/game/estate.json"
const ROLES := ["cook", "steward", "guard_captain"]
const GIFTS := ["business", "heirloom", "animal", "gear"]   # what a will can leave by name
const NOTED := 4   # how many of them a line names
const GIFTS_MAX := 100

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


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

## What a business is known by: its kind, and from the second of a kind on its number too ("smithy", "smithy_2"). The first of a kind is as
## it was saved when a house had one of each, and rolls the same dice.
static func uid(b: Dictionary) -> String:
	return str(b["kind"]) if int(b.get("no", 1)) <= 1 else "%s_%d" % [b["kind"], int(b["no"])]


static func businesses(d: GameDynasty) -> Array:
	return _list(d, "businesses")


static func business(d: GameDynasty, id: String) -> Dictionary:
	for b in _list(d, "businesses"):
		if uid(b) == id:
			return b
	return {}


## A business in words: its name, its town once the house has more than one of the kind (or `whole`), and its number in a town that has several.
static func business_name(d: GameDynasty, b: Dictionary, whole: bool = false) -> String:
	var name := str(data()["businesses"]["kinds"][str(b["kind"])]["name"])
	var same := businesses(d).filter(func(x): return x["kind"] == b["kind"])
	if same.size() < 2 and not whole:
		return name
	var here := same.filter(func(x): return x["town"] == b["town"])
	return text("biz_name" if here.size() < 2 else "biz_name_no", {"name": name, "town": _place_name(str(b["town"])), "n": GameText.num(here.find(b) + 1)})


## How many of `kind` the family runs in `town`.
static func count_in(d: GameDynasty, kind: String, town: String) -> int:
	return businesses(d).filter(func(x): return str(x["kind"]) == kind and str(x["town"]) == town).size()


## The share of its earnings the `rank`th best of a kind in one town makes (0 the best): the town has only so many buyers. This and
## `place_mult` are the one place where a town bears on a business: a family that comes to own a town would change them here.
static func crowd_share(rank: int) -> float:
	var c: Array = data()["businesses"]["crowd"]
	return float(c[clampi(rank, 0, c.size() - 1)])


## What its town and the heir's time leave of a business's earnings: less for the second and third of a kind in one town, and for one with
## no manager past the number the heir can watch over. Exactly 1.0 for a house with one of each kind.
static func place_mult(d: GameDynasty, b: Dictionary) -> float:
	var list := businesses(d)
	var me := list.find(b)
	var rank := 0
	for i in list.size():
		if i != me and list[i]["kind"] == b["kind"] and list[i]["town"] == b["town"] and (int(list[i]["level"]) > int(b["level"]) or (int(list[i]["level"]) == int(b["level"]) and i < me)):
			rank += 1
	return crowd_share(rank) * (float(data()["businesses"]["unwatched"]) if not watched(d, b) else 1.0)


## Whether someone minds the business: a manager, or the heir, who can watch over the first `heir_watches` without one.
static func watched(d: GameDynasty, b: Dictionary) -> bool:
	if bool(b.get("manager", false)):
		return true
	var alone := businesses(d).filter(func(x): return not bool(x.get("manager", false)))
	return alone.find(b) < int(data()["businesses"]["heir_watches"])


static func manage_mult(d: GameDynasty) -> float:
	var b: Dictionary = data()["businesses"]
	return clampf(float(b["mgmt_base"]) + float(b["mgmt_per_level"]) * float(d.heir.level - d.gen * 2), float(b["mgmt_min"]), float(b["mgmt_max"]))


## What a business would earn in a plain year, before luck and reinvestment.
static func business_income(d: GameDynasty, b: Dictionary) -> int:
	var def: Dictionary = data()["businesses"]["kinds"][str(b["kind"])]
	var m := float(data()["businesses"]["manager_mult"]) if bool(b.get("manager", false)) else manage_mult(d)
	m *= 1.0 + float(data()["staff"]["steward_bonus"]) * staff_effect(d, "steward")
	m *= place_mult(d, b)
	if not d.kingdom.is_empty() and GameKingdom.rules(d, str(b["town"])):   # (in a town the house holds)
		m *= float(data()["businesses"]["owned_town"])
	return int(round(float(def["income"]) * float(b["level"]) * m * _scale(d)))


static func upgrade_cost(d: GameDynasty, b: Dictionary) -> int:
	return _gold(d, float(data()["businesses"]["upgrade_cost"]) * float(b["level"]))


static func found_error(d: GameDynasty, kind: String) -> String:
	if _busy(d) or not data()["businesses"]["kinds"].has(kind):
		return text("busy")
	if not in_town(d):
		return text("not_town")
	if count_in(d, kind, d.world.location) >= (data()["businesses"]["crowd"] as Array).size():
		return text("biz_full", {"town": _place_name(d.world.location)})
	if d.heir.gold < _gold(d, data()["businesses"]["kinds"][kind]["found"]):
		return text("no_gold")
	return ""


static func found(d: GameDynasty, kind: String) -> Dictionary:
	var why := found_error(d, kind)
	if why != "":
		return _no(why)
	var def: Dictionary = data()["businesses"]["kinds"][kind]
	var price := _gold(d, def["found"])
	d.heir.gold -= price
	var list := _list(d, "businesses")
	var b := {"kind": kind, "town": d.world.location, "level": 1, "reinvest": 0.0, "manager": false, "chest": 0, "spent": price}
	while not business(d, uid(b)).is_empty():
		b["no"] = int(b.get("no", 1)) + 1
	list.append(b)
	_e(d)["businesses"] = list
	return _ok(d, text("biz_founded", {"heir": d.heir.name, "a_name": GameText.a_an(str(def["name"])), "town": _place_name(d.world.location)}))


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
	_grow(d, b)
	return _ok(d, text("biz_upgraded", {"name": business_name(d, b), "level": GameText.num(int(b["level"]))}))


static func set_reinvest(d: GameDynasty, kind: String, share: float) -> void:
	var b := business(d, kind)
	if not b.is_empty() and data()["businesses"]["reinvest"].any(func(x): return is_equal_approx(float(x), share)):
		b["reinvest"] = share


static func set_manager(d: GameDynasty, kind: String, on: bool) -> void:
	var b := business(d, kind)
	if not b.is_empty():
		b["manager"] = on


## A level more, paid for: the gold is counted as put into the business.
static func _grow(d: GameDynasty, b: Dictionary) -> void:
	b["spent"] = put_in(b) + upgrade_cost(d, b)
	b["level"] = int(b["level"]) + 1


## The gold put into a business at the level it stands at. One from a save before this was counted is taken at the first generation's prices.
static func put_in(b: Dictionary) -> int:
	if b.has("spent"):
		return int(b["spent"])
	var bd: Dictionary = data()["businesses"]
	var lv := int(b["level"])
	return int(bd["kinds"][str(b["kind"])]["found"]) + int(bd["upgrade_cost"]) * (lv * (lv - 1) / 2)


## What a business sells for: `sell_share` of the gold put into it, and what is in its chest. Never more than it cost.
static func sale_price(b: Dictionary) -> int:
	return int(floor(float(put_in(b)) * float(data()["businesses"]["sell_share"]))) + int(b["chest"])


static func sell_business(d: GameDynasty, id: String) -> Dictionary:
	var b := business(d, id)
	if _busy(d) or b.is_empty():
		return _no(text("busy"))
	var gold := sale_price(b)
	var name := business_name(d, b)
	_list(d, "businesses").erase(b)
	d.heir.gold += gold
	return _ok(d, text("biz_sold", {"heir": d.heir.name, "name": name, "gold": GameText.num(gold)}))


static func _businesses_year(d: GameDynasty, y: int, out: Array) -> void:
	var bd: Dictionary = data()["businesses"]
	var kept: Array = []
	var many := businesses(d).size() > int(bd["told_apart"])   # (a line each a year would bury the rest of the chronicle)
	var sum := 0
	for b in _list(d, "businesses"):
		var def: Dictionary = bd["kinds"][str(b["kind"])]
		var name := business_name(d, b)
		var r := _dice(d, ["business", uid(b), y])
		var fail := float(def["fail"]) * (float(bd["manager_fail_mult"]) if bool(b["manager"]) else 1.0)
		if bool(b["manager"]):
			d.heir.gold -= mini(d.heir.gold, _gold(d, bd["manager_wage"]))
		if r.randf() < fail:
			if b.has("spent"):
				b["spent"] = int(b["spent"]) * (int(b["level"]) - 1) / int(b["level"])
			b["level"] = int(b["level"]) - 1
			if int(b["level"]) <= 0:
				out.append(text("biz_failed", {"name": name}))
				continue
			out.append(text("biz_bad", {"name": name, "level": GameText.num(int(b["level"]))}))
		else:
			var luck: Array = bd["luck"]
			var gold := int(round(float(business_income(d, b)) * r.randf_range(float(luck[0]), float(luck[1]))))
			var keep := int(round(float(gold) * float(b["reinvest"])))
			d.heir.gold += gold - keep
			sum += gold - keep
			if gold - keep > 0 and not many:
				out.append(text("biz_paid", {"name": name, "gold": GameText.num(gold - keep)}))
			b["chest"] = int(b["chest"]) + keep
			if int(b["level"]) < int(bd["max_level"]) and int(b["chest"]) >= upgrade_cost(d, b):
				b["chest"] = int(b["chest"]) - upgrade_cost(d, b)
				_grow(d, b)
				out.append(text("biz_grew", {"name": name, "level": GameText.num(int(b["level"]))}))
		kept.append(b)
	if many and sum > 0:
		out.append(text("biz_paid_all", {"gold": GameText.num(sum)}))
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


## `own` is the family's own strongroom (GameRooms), which reaches the vault from where it stands.
static func vault_error(d: GameDynasty, own: bool = false) -> String:
	if _busy(d):
		return text("busy")
	if not own and d.world.location != home() and not d.world.has_service(str(data()["vault"]["service"])):
		return text("vault_where")
	return ""


static func deposit(d: GameDynasty, gold: int, own: bool = false) -> Dictionary:
	var why := vault_error(d, own)
	if why != "":
		return _no(why)
	if gold <= 0 or d.heir.gold < gold:
		return _no(text("no_gold"))
	d.heir.gold -= gold
	_e(d)["vault"] = vault(d) + gold
	return _ok(d, text("vault_in", {"heir": d.heir.name, "gold": GameText.num(gold)}))


static func withdraw(d: GameDynasty, gold: int, own: bool = false) -> Dictionary:
	var why := vault_error(d, own)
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
	var w := _dict(d, "will").duplicate()
	w["share"] = share
	_e(d)["will"] = w
	return _ok(d, text("will_made", {"heir": d.heir.name, "pct": _pct(share)}))


## At succession (from on_succession), the parent's will divides the gold: the other children's share is taken from the new heir's
## inheritance; a share below the fair one raises the grudge of each child passed over now, a fair or larger share lowers it.
static func _read_will(d: GameDynasty, c: GameHeir, out: Array) -> void:
	var share := will_share(d)
	var left := gifts_from(d, c)
	var got := {}   # what each child gets of the house, before any of it goes (only with a thing left by name)
	if not left.is_empty():
		for x in d.candidates:
			got[x.full_name()] = will_part(d, x, c)
	elif not _dict(d, "will").get("gifts", []).is_empty() and GameDebts.behind(d):
		out.append(text("will_owed"))
	_e(d).erase("will")
	if not left.is_empty():
		_hand_over(d, c, left, out)
	if share < 0.0 and left.is_empty():
		return
	share = maxf(0.0, share)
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
			if not left.is_empty():
				delta = (float(wd["fair"]) - float(got.get(str(r["name"]), share))) * float(wd["grudge_per_share"])
				if not is_zero_approx(delta):
					out.append(text("will_bitter_one" if delta > 0.0 else "will_soothed_one", {"name": r["name"]}))
			r["grudge"] = snappedf(clampf(float(r["grudge"]) + delta, 0.0, GameHall.setting("grudge_max")), 0.001)
			touched = true
	if not left.is_empty():
		d.rivals = d.rivals.filter(func(r): return int(r["gen"]) != d.gen or float(r["grudge"]) > 0.0)   # nothing held against the house: no rival
	elif touched and not is_zero_approx(delta):
		out.append(text("will_bitter" if delta > 0.0 else "will_soothed"))


# The things a will leaves by name. `will.gifts` is [{what, id, to}]: `what` one of GIFTS, `id` the business (uid), the heirloom's name, the
# item or the animal's id as text, `to` the child's id. The home itself, its walls and its gardens stay with the house: they are the family's
# ground, and cannot be carried off. A gift counts only while the thing is the house's and the child is at home (GameFamilyDrama.at_home),
# so one sold, stolen, or left to a child who has since wed away or gone simply lapses.

## Everything a will could leave: [{what, id, name, value}], the most valuable first in each sort. `value` is what it would sell for.
static func leavable(d: GameDynasty) -> Array:
	var out: Array = []
	if d.heir == null:
		return out
	for b in businesses(d):
		out.append({"what": "business", "id": uid(b), "name": text("gift_business", {"name": business_name(d, b, true), "level": GameText.num(int(b["level"]))}), "value": sale_price(b)})
	for h in d.heirlooms:
		if typeof(h) == TYPE_DICTIONARY and str(h.get("name", "")) != "":
			out.append({"what": "heirloom", "id": str(h["name"]), "name": str(h["name"]), "value": _gold(d, data()["wills"]["heirloom_worth"]) * (1 + GameHeirlooms.level(h))})
	for e in d.roster:
		out.append({"what": "animal", "id": str(int(e["id"])), "name": text("gift_animal", {"name": e["name"], "species": str(GameCombat.creature_def(str(e["species"])).get("name", e["species"])).to_lower()}), "value": GameRanch.sell_price(e, d)})
	var seen := {}
	for id in d.heir.equipment.values() + d.heir.inventory:
		if str(id) != "" and not seen.has(id) and GameItems.slot_of(str(id)) in GameItems.SLOTS:
			seen[id] = true
			out.append({"what": "gear", "id": str(id), "name": GameItems.item_name(str(id)), "value": GameItems.sell_price(d, str(id))})
	out.sort_custom(func(a, b): return GIFTS.find(a["what"]) < GIFTS.find(b["what"]) if a["what"] != b["what"] else (int(a["value"]) > int(b["value"]) if a["value"] != b["value"] else str(a["id"]) < str(b["id"])))
	return out


## The children a will may name: those at home while the heir lives, those there to be chosen once they are dead.
static func will_children(d: GameDynasty) -> Array:
	return d.candidates.filter(func(c): return c.companion_id == "") if not d.candidates.is_empty() else GameFamilyDrama.at_home(d)


## The gifts that hold now: [{what, id, name, value, to, child}].
static func gifts(d: GameDynasty) -> Array:
	var rows: Array = _dict(d, "will").get("gifts", [])
	var out: Array = []
	if rows.is_empty():
		return out
	var kids := will_children(d)
	var things := leavable(d)
	for g in rows:
		var who: Array = kids.filter(func(c): return c.id == int(g["to"]))
		var what: Array = things.filter(func(t): return t["what"] == g["what"] and t["id"] == g["id"])
		if not who.is_empty() and not what.is_empty():
			out.append((what[0] as Dictionary).merged({"to": int(g["to"]), "child": who[0].name}))
	return out


static func give_error(d: GameDynasty, what: String, id: String, to: int) -> String:
	if _busy(d):
		return text("busy")
	if not will_children(d).any(func(c): return c.id == to):
		return text("will_no_child")
	if not leavable(d).any(func(t): return t["what"] == what and t["id"] == id):
		return text("will_no_thing")
	return ""


## Writes into the will that a thing goes to child `to` (in place of whoever it was left to). Nothing moves until the heir dies.
static func give(d: GameDynasty, what: String, id: String, to: int) -> Dictionary:
	var why := give_error(d, what, id, to)
	if why != "":
		return _no(why)
	_unwrite(d, what, id)
	var w := _dict(d, "will")
	if not w.has("gifts"):
		w["gifts"] = []
	(w["gifts"] as Array).append({"what": what, "id": id, "to": to})
	_e(d)["will"] = w
	for g in gifts(d):
		if g["what"] == what and g["id"] == id:
			return _ok(d, text("will_given", {"heir": d.heir.name, "thing": g["name"], "name": g["child"]}))
	return _no(text("busy"))


## Strikes a thing out of the will: it stays with the house.
static func take_back(d: GameDynasty, what: String, id: String) -> Dictionary:
	if _busy(d) or not _unwrite(d, what, id):
		return _no(text("busy"))
	return _ok(d, text("will_struck", {"heir": d.heir.name}))


## A child wed away or gone while the heir lives has given up their claim, and what the will left them with it. (A wedding the new heir
## sees to, for a child promised before the old one died, takes nothing back: they were at home when the will was read.)
static func child_left(d: GameDynasty, c: GameHeir) -> void:
	if d.state != "life" or not d.candidates.is_empty():
		return
	var mine: Array = _dict(d, "will").get("gifts", []).filter(func(g): return int(g["to"]) == c.id)
	for g in mine:
		_unwrite(d, str(g["what"]), str(g["id"]))
	if not mine.is_empty():
		d._say(text("will_lapses", {"name": c.name}))


static func _unwrite(d: GameDynasty, what: String, id: String) -> bool:
	var w := _dict(d, "will")
	var rows: Array = w.get("gifts", [])
	var kept := rows.filter(func(g): return g["what"] != what or g["id"] != id)
	if kept.size() == rows.size():
		return false
	w["gifts"] = kept
	if kept.is_empty():
		w.erase("gifts")
	if w.is_empty():
		_e(d).erase("will")
	return true


## What leaves the house if `c` is the next heir: the gifts to the others. Nothing while the house is behind on a debt: the bank comes first.
static func gifts_from(d: GameDynasty, c: GameHeir) -> Array:
	if _dict(d, "will").get("gifts", []).is_empty() or GameDebts.behind(d):
		return []
	return gifts(d).filter(func(g): return int(g["to"]) != c.id)


## How well the will does by child `x` when `c` is the next heir, on the scale of the gold's share: that share, and the worth of what is left
## them by name against all there was to leave, as if each of the others got as much.
static func will_part(d: GameDynasty, x: GameHeir, c: GameHeir) -> float:
	var share := maxf(0.0, will_share(d))
	var pool := float(d.heir.gold)
	for t in leavable(d):
		pool += float(t["value"])
	var mine := 0.0
	for g in gifts_from(d, c):
		if int(g["to"]) == x.id:
			mine += float(g["value"])
	var others := will_children(d).filter(func(k): return k != c).size()
	return clampf(share + mine * float(maxi(1, others)) / maxf(1.0, pool), 0.0, 1.0)


## What the will does to the bond between child `x` and the next heir `c` (GameFamilyDrama.takes_it adds it, so it bears on who stands by
## them): better the more they get over a fair share, worse the less. 0 with nothing left by name.
static func will_bond(d: GameDynasty, x: GameHeir, c: GameHeir) -> int:
	if gifts_from(d, c).is_empty():
		return 0
	var wd: Dictionary = data()["wills"]
	var top := int(wd["bond_max"])
	return clampi(int(round((will_part(d, x, c) - float(wd["fair"])) * float(wd["bond_per_share"]))), -top, top)


## For the succession screen: what leaves the family if candidate `i` is chosen, "" for nothing.
static func will_note(d: GameDynasty, i: int) -> String:
	if i < 0 or i >= d.candidates.size() or not d.saga.has("estate"):
		return ""
	var bits: Array = gifts_from(d, d.candidates[i]).map(func(g): return text("will_note_one", {"thing": g["name"], "name": g["child"]}))
	if bits.is_empty():
		return ""
	var more := bits.size() - NOTED
	return text("will_note", {"list": "; ".join(bits.slice(0, NOTED)) + (text("will_more", {"n": GameText.num(more)}) if more > 0 else "")})


## The things left by name go out of the house with those they were left to.
static func _hand_over(d: GameDynasty, c: GameHeir, left: Array, out: Array) -> void:
	for x in d.candidates:
		var names: Array = left.filter(func(g): return int(g["to"]) == x.id).map(func(g): return g["name"])
		if not names.is_empty():
			var more := names.size() - NOTED
			out.append(text("will_goes", {"name": x.full_name(), "things": ", ".join(names.slice(0, NOTED)) + (text("will_more", {"n": GameText.num(more)}) if more > 0 else "")}))
	for g in left:
		part_with(d, g)
	c.heirloom_bonus = d.heirloom_bonus()
	c.hp = mini(c.hp, c.max_hp())
	c.mp = mini(c.mp, c.max_mp())


## Takes a thing (a `leavable` row, or the bank's "goods") out of the house, for nothing.
static func part_with(d: GameDynasty, g: Dictionary) -> void:
	var id := str(g["id"])
	match str(g["what"]):
		"business":
			_list(d, "businesses").erase(business(d, id))
		"heirloom":
			for i in d.heirlooms.size():
				if typeof(d.heirlooms[i]) == TYPE_DICTIONARY and str(d.heirlooms[i].get("name", "")) == id:
					d.heirlooms.remove_at(i)
					break
		"animal":
			GameRanch.part_with(d, GameRanch.find(d, int(id)))
		"gear":
			var h := d.heir
			if id in h.inventory:   # the spare before the one worn
				h.inventory.erase(id)
			else:
				for slot in h.equipment:
					if str(h.equipment[slot]) == id:
						h.equipment[slot] = ""
			if not GameItems.owns(h, id):
				h.tainted_gear.erase(id)
			GameWear.forget(h, id)
			GameGems.let_go(h, id)
		"goods":
			_dict(d, "market")["goods"] = 0


# ---------------------------------------------------------------- what the house is worth (GameDebts asks)

## What the family owns in gold: the purse and the vault, what is on the road, and what its businesses, animals, goods and gear would fetch.
static func worth(d: GameDynasty) -> int:
	var n := d.heir.gold + vault(d)
	for cv in _list(d, "caravans"):
		n += int(cv["gold"])
	for t in leavable(d):
		if t["what"] != "heirloom":   # (no bank can put a price on a legend's leaving)
			n += int(t["value"])
	return n + _goods_worth(d)


static func _goods_worth(d: GameDynasty) -> int:
	return int(float(goods(d) * _gold(d, data()["market"]["lot_price"])) * float(data()["market"]["sell_share"]))


## The one thing the bank would take for a debt of `owed`: gold from the vault while there is any, else the least business, animal or store
## of goods that covers it, else the most valuable; {} when there is none. The heir's mount and gear are left alone.
static func pledge(d: GameDynasty, owed: int) -> Dictionary:
	if vault(d) > 0:
		return {"what": "vault", "id": "", "name": text("pledge_vault", {"gold": GameText.num(mini(owed, vault(d)))}), "value": mini(owed, vault(d))}
	var all := leavable(d).filter(func(t): return t["what"] == "business" or (t["what"] == "animal" and not bool(GameRanch.find(d, int(t["id"])).get("mounted", false))))
	if goods(d) > 0:
		all.append({"what": "goods", "id": "goods", "name": text("pledge_goods", {"n": GameText.num(goods(d))}), "value": _goods_worth(d)})
	var best := {}
	for t in all:
		var covers := int(t["value"]) >= owed
		var had := not best.is_empty() and int(best["value"]) >= owed
		if best.is_empty() or (covers and (not had or int(t["value"]) < int(best["value"]))) or (not covers and not had and int(t["value"]) > int(best["value"])):
			best = t
	return best


## The bank takes a `pledge`. What it was worth over the debt comes back to the heir.
static func seize(d: GameDynasty, p: Dictionary) -> void:
	if p["what"] == "vault":
		_e(d)["vault"] = vault(d) - int(p["value"])
	else:
		part_with(d, p)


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
					and list.size() < dd["businesses"]["kinds"].size() * towns.size() * (dd["businesses"]["crowd"] as Array).size():
				var no := GameLoad.whole(b.get("no"), 1, 1, 100000)
				if list.any(func(x): return str(x["kind"]) == str(b["kind"]) and int(x.get("no", 1)) == no):
					continue
				var share := float(b.get("reinvest", 0.0)) if _num(b.get("reinvest")) else 0.0
				if not dd["businesses"]["reinvest"].any(func(x): return is_equal_approx(float(x), share)):
					share = 0.0
				list.append({"kind": str(b["kind"]), "town": str(b["town"]), "level": clampi(int(b["level"]), 1, int(dd["businesses"]["max_level"])), "reinvest": share,
					"manager": typeof(b.get("manager")) == TYPE_BOOL and b["manager"], "chest": maxi(0, int(b["chest"])) if _num(b.get("chest")) else 0})
				if GameLoad.is_num(b.get("spent")):   # (none in a save from before a business could be sold: put_in works it out)
					list.back()["spent"] = GameLoad.whole(b["spent"], 0, 0, 1000000000)
				if no > 1:
					list.back()["no"] = no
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
	var left: Array = []
	for g in GameLoad.dicts(GameLoad.dict(w).get("gifts")):
		if GameLoad.text(g.get("what")) in GIFTS and GameLoad.text(g.get("id")) != "" and GameLoad.is_num(g.get("to")) and left.size() < GIFTS_MAX \
				and left.all(func(x): return x["what"] != g["what"] or x["id"] != g["id"]):
			left.append({"what": g["what"], "id": g["id"], "to": GameLoad.whole(g["to"], 0, 0)})
	if not left.is_empty():
		if not clean.has("will"):
			clean["will"] = {}
		clean["will"]["gifts"] = left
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
	var crowd: Array = d["businesses"]["crowd"]
	for i in crowd.size():
		if float(crowd[i]) <= 0.0 or float(crowd[i]) > (1.0 if i == 0 else float(crowd[i - 1])):
			out.append("businesses: crowd must fall from 1 and stay above 0")
	if crowd.is_empty() or float(crowd[0]) != 1.0:
		out.append("businesses: the first of a kind in a town must earn whole (crowd)")
	if float(d["businesses"]["sell_share"]) < 0.0 or float(d["businesses"]["sell_share"]) >= 1.0:
		out.append("businesses: sell_share must be below 1, or selling and founding again would cost nothing")
	if int(d["businesses"]["heir_watches"]) < d["businesses"]["kinds"].size():
		out.append("businesses: the heir must be able to watch over one of each kind (heir_watches), as before there could be more")
	if float(d["businesses"]["unwatched"]) <= 0.0 or float(d["businesses"]["unwatched"]) > 1.0:
		out.append("businesses: unwatched must be above 0 and at most 1")
	if float(d["businesses"].get("owned_town", 0.0)) < 1.0 or float(d["businesses"]["owned_town"]) > 1.1:
		out.append("businesses: owned_town (a business in a town the house holds) is 1 to 1.1")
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
