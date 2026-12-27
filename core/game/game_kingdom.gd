## The kingdom, stage 1: the Charter (data/world/kingdom.json; ui/play/kingdom_panel.gd). The house wins a town's regard with gifts and
## services, buys its charter, and holds it from heir to heir: its tax, its chest, its order, and the house's share of what is left over.
## THE STATE is `GameDynasty.kingdom` (saved only when not empty, `load_state`), always written in the order of KEYS: `holdings` (Array of
## {id, kind, name, x, z, arch, since, paid, homes, order, low, tax, share, chest, feast}), `regard` (the towns being courted, Array of
## {id, name, x, z, arch, gifts, year, given, deeds, service}) and `fight` (the service being fought). Whole numbers all through. A holding
## keeps its own name and place, so a far town is held and managed with its block unloaded. `GameDynasty.kingdom_gen` is written (CURRENT) with
## the first holding and never by a new game, so later stages can add yearly dice without touching a house that has not adopted them.
## A TOWN'S ID IS ALWAYS PASSED IN. `d.world.location` is the last home place even when the heir stands in a far town, so whoever knows
## where the heir is (the open world: GameSandbox.town_id; the text game: `place_in`) says so. `d.far_at` tells the prices the same.
## Nothing here draws the dynasty's dice, asks for a tile or a plan by the year, or does anything at all for a house with no kingdom:
## `on_years` and `on_succession` return at once and `mult` is exactly 1.0. The autopilot never presses any of these buttons.
## MONEY: the chest is one-way; the purse gets only the house's share of a year's surplus; a lean year is paid by the chest, then by order,
## never by the purse; nothing here counts in GameEstate.worth or can be pledged; giving up returns part of what was paid, never more.
## LATER STAGES add their script to PARTS and may have any of: `load_part(saved, holding)`, `on_year(d, holding, year, told)`,
## `on_realm_year(d, year, first, told)` (once a year for the whole kingdom), `on_leave(d, id)`, `on_adopt(d, from)` (the new laws),
## `on_succession(d, heir, msgs)`, `mult(d, key) -> float`, `row(panel, holding)` (a section on the holding's card), `validate()`.
class_name GameKingdom
extends RefCounted

const PATH := "res://data/world/kingdom.json"
const CURRENT := 4   # 1 the Charter, 2 the Watch (GameWatch.LAWS), 3 the league (GameLeague.LAWS), 4 the crown (GameCrown.LAWS): a house on a lower number keeps its rules until it adopts the new ones (`adopt`)
const ADULT := GameFamilyDrama.ADULT   # nobody younger rules (young_error)
const KEYS := ["holdings", "regard", "threat", "pacts", "request", "crown", "fight"]   # the order they are saved in (threat, pacts, request and crown are later stages')
const GOLD_MAX := 1_000_000_000
const OUT := "-"   # `d.far_at` when the heir is out in the far world and in no town of the house

static var PARTS: Array = [
	GameSettle,   # stage 2: a town raised at a ruin
	GameWatch,   # stage 3: the watch, and the hosts that come
	GameWorks,   # stage 4: the market, the shops and the works
	GameLeague,   # stage 5: pacts with other towns, and what allies ask (after the Watch: a host comes first)
	GameCrown,   # stage 6: the crown, its governors and oaths
]   # the later stages' scripts, each a line here
static var _heard: Dictionary = {}   # a hook's name -> the parts that have it (`_parts_with`)
static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func _n(part: String, key: String) -> int:
	return int(data()[part][key])


static func _f(part: String, key: String) -> float:
	return float(data()[part][key])


static func _gold(d: GameDynasty, base: float) -> int:
	return maxi(1, int(round(base * GameData.enemy_scale(d.gen))))


static func _year(d: GameDynasty) -> int:
	return int(floor(d.world.year))


static func _busy(d: GameDynasty) -> bool:
	return d.state != "life" or d.heir == null or d.battle != null or d.has_pending_event()


static func _ok(d: GameDynasty, line: String) -> Dictionary:
	d._say(line)
	return {"ok": true, "message": line}


static func _no(why: String) -> Dictionary:
	return {"ok": false, "message": why}


static func _parts_with(method: String) -> Array:
	var known: Dictionary = _heard.get(method, {})   # (asking a script for its methods is slow: once for each list of parts)
	if known.is_empty() or known["of"] != PARTS:
		known = {"of": PARTS.duplicate(), "list": PARTS.filter(func(p): return (p as Script).get_script_method_list().any(func(m): return str(m["name"]) == method))}
		_heard[method] = known
	return known["list"]


# ---------------------------------------------------------------- the state

static func _list(d: GameDynasty, key: String) -> Array:
	var v: Variant = d.kingdom.get(key)
	return v if typeof(v) == TYPE_ARRAY else []


## Writes one part of the state, keeping the whole in the order of KEYS and leaving out what is empty.
static func _put(d: GameDynasty, key: String, v: Variant) -> void:
	var out := {}
	for k in KEYS:
		var w: Variant = v if k == key else d.kingdom.get(k)
		if w != null and not w.is_empty():
			out[k] = w
	d.kingdom = out


static func holdings(d: GameDynasty) -> Array:
	return _list(d, "holdings")


## The house's holding with this id, {} for none.
static func holding(d: GameDynasty, id: String) -> Dictionary:
	for h in holdings(d):
		if str(h["id"]) == id:
			return h
	return {}


static func holds(d: GameDynasty, id: String) -> bool:
	return not d.kingdom.is_empty() and not holding(d, id).is_empty()


## The towns being courted.
static func courted(d: GameDynasty) -> Array:
	return _list(d, "regard")


static func courting(d: GameDynasty, id: String) -> Dictionary:
	for r in courted(d):
		if str(r["id"]) == id:
			return r
	return {}


## The town the text game has the heir in, "" in none. (The open world passes its own: GameSandbox.town_id.)
static func place_in(d: GameDynasty) -> String:
	return d.world.location if d.world.location in GameTown.towns() else ""


# ---------------------------------------------------------------- a town

## A town as it is, home or far, owned or not: {id, name, x, z, arch, far, city}, {} for an id that is no town. Works with nothing loaded.
static func town(d: GameDynasty, id: String) -> Dictionary:
	var h := holding(d, id) if not d.kingdom.is_empty() else {}
	if h.is_empty() and not d.kingdom.is_empty():
		h = courting(d, id)
	if not h.is_empty():
		return _town(id, str(h["name"]), int(h["x"]), int(h["z"]), str(h["arch"]))
	if GameFarTravel.is_far_town(id):
		var p := GameFarTravel.place_of(d.seed_value, id)
		if p.is_empty():
			return {}
		var arch := str(p.get("archetype", GameFarTravel.record(d, id).get("arch", "")))
		if arch == "":   # (known only by its name and place: its block says what kind of town it is)
			var q := GameFarTravel.parse(id)
			for f in GameFarPlaces.places_of(d.seed_value, Vector2i(int(q["bx"]), int(q["bz"]))):
				if str(f["id"]) == id:
					arch = str(f.get("archetype", ""))
		return _town(id, str(p["name"]), int(p["x"]), int(p["z"]), arch)
	if id not in GameTown.towns():
		return {}
	var a := GameWorldGen.anchor(id)
	return _town(id, str(GameWorld.place(id).get("name", id)), int(a["x"]), int(a["z"]), id)


static func _town(id: String, name: String, x: int, z: int, arch: String) -> Dictionary:
	return {"id": id, "name": name, "x": x, "z": z, "arch": arch, "far": GameFarTravel.is_far_town(id), "city": GameTownPlan.is_city_home(arch)}


## The homes of a town: the houses its plan has, or the data's count for one that is not loaded.
static func homes_of(t: Dictionary) -> int:
	var n := 0
	for b in GameTown.buildings(str(t["id"])):
		if str(b["kind"]) == "house":
			n += 1
	return n if n > 0 else _n("charter", "city_homes" if bool(t["city"]) else "homes")


## The faction that keeps a home town, "" for none.
static func keeper(id: String) -> String:
	return str(GameFactions.data()["towns"].get(id, ""))


## The rival house that has claimed a town, "" for none.
static func rival_of(d: GameDynasty, id: String) -> String:
	if GameFarTravel.is_far_town(id):
		return ""
	var c := GameRivals.claim(d, "town", id)
	return str(c["rival"]) if not c.is_empty() and bool(c["taken"]) else ""


# ---------------------------------------------------------------- regard

## What a town's regard for the house is made of, [[what, points], ...]: what was given and done, and what the house already is there.
## The last three are read from where they live (GameSaga's towns and offices, GameHouseGoals) and kept nowhere here.
static func regard_parts(d: GameDynasty, id: String) -> Array:
	var out: Array = []
	var r := courting(d, id)
	if not r.is_empty():
		out.append(["gifts", int(r["gifts"])])
		out.append(["deeds", int(r["deeds"])])
	if not GameFarTravel.is_far_town(id):
		out.append(["level", GameSaga.town_level(d, id) * _n("regard", "town_level")])
		out.append(["office", _n("regard", "office") if str(GameSaga.office_in(d, id)) != "" else 0])
		out.append(["goal", _n("regard", "goal") if GameHouseGoals.done(d).has("rule_" + id) else 0])
	return out.filter(func(p): return int(p[1]) > 0)


static func regard(d: GameDynasty, id: String) -> int:
	var n := 0
	for p in regard_parts(d, id):
		n += int(p[1])
	return clampi(n, 0, 100)


static func regard_need(d: GameDynasty, id: String) -> int:
	return _n("regard", "need_rival" if rival_of(d, id) != "" else "need")


## Nobody under 18 rules a town (some families name an heir at 14): until then the house's elders keep its towns as they stand. Nothing
## is bought, set, given or given up, nobody calls the heir lord or lady, and no year counts toward losing a town. "" once they are grown.
static func young_error(d: GameDynasty) -> String:
	return text("too_young", {"heir": d.heir.name, "age": GameText.num(ADULT)}) if d.heir != null and d.heir.age < float(ADULT) else ""


## Why nothing of a holding can be ordered now: a heir too young, or a town held against the house (GameWatch) or
## back from the heir (GameCrown). "" when it can.
static func shut_error(d: GameDynasty, h: Dictionary) -> String:
	if GameWatch.occupied(h):
		return GameWatch.text("taken_shut", {"town": h["name"]})
	if GameCrown.is_back(d, str(h["id"])):
		return GameCrown.text("back_shut", {"name": GameCrown.back(d)["name"], "town": h["name"]})
	return young_error(d)


## Whether a town obeys the house: held, and by nobody else.
static func rules(d: GameDynasty, id: String) -> bool:
	return holds(d, id) and not GameWatch.occupied(holding(d, id)) and not GameCrown.is_back(d, id)


## Takes on the laws of the later stages (the panel asks first): what they bring starts from now.
static func adopt(d: GameDynasty) -> Dictionary:
	if _busy(d) or holdings(d).is_empty() or d.kingdom_gen >= CURRENT:
		return _no(text("busy"))
	if young_error(d) != "":
		return _no(young_error(d))
	var from := d.kingdom_gen
	d.kingdom_gen = CURRENT
	for p in _parts_with("on_adopt"):
		p.on_adopt(d, from)
	var said: Array = []
	for p in [GameWatch, GameLeague, GameCrown]:
		if from < p.LAWS:
			said.append(p.text("adopted", {"house": d.dynasty_name}))
	return _ok(d, " ".join(said))


## Why a town cannot be courted at all ("" when it can).
static func court_error(d: GameDynasty, id: String) -> String:
	if _busy(d):
		return text("busy")
	if young_error(d) != "":
		return young_error(d)
	var t := town(d, id)
	if t.is_empty():
		return text("no_town")
	if holds(d, id):
		return text("held_already")
	if id in data()["not_for_sale"]:
		return text("not_sold", {"town": t["name"]})
	if courting(d, id).is_empty() and courted(d).size() >= _n("limits", "courted"):
		return text("courted_full", {"n": GameText.num(courted(d).size())})
	return ""


static func _court(d: GameDynasty, id: String) -> Dictionary:
	var r := courting(d, id)
	if r.is_empty():
		var t := town(d, id)
		r = {"id": id, "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "gifts": 0, "year": 0, "given": 0, "deeds": 0, "service": -1}
		_put(d, "regard", courted(d) + [r])
	return r


static func gift_gold(d: GameDynasty) -> int:
	return _gold(d, _f("regard", "gift_gold"))


static func gift_error(d: GameDynasty, id: String) -> String:
	var why := court_error(d, id)
	if why != "":
		return why
	var r := courting(d, id)
	var points := _n("regard", "gift_points")
	if int(r.get("gifts", 0)) + points > _n("regard", "gift_max"):
		return text("gift_max")
	if int(r.get("year", 0)) == _year(d) and int(r.get("given", 0)) + points > _n("regard", "gift_year"):
		return text("gift_year")
	if d.heir.gold < gift_gold(d):
		return text("gold_short", {"gold": GameText.num(gift_gold(d))})
	return ""


## Gives gold to the town the heir stands in. The gold is the town's: nothing ever brings it back.
static func give(d: GameDynasty, id: String) -> Dictionary:
	var why := gift_error(d, id)
	if why != "":
		return _no(why)
	var gold := gift_gold(d)
	d.heir.gold -= gold
	var r := _court(d, id)
	if int(r["year"]) != _year(d):
		r["year"] = _year(d)
		r["given"] = 0
	r["given"] = int(r["given"]) + _n("regard", "gift_points")
	r["gifts"] = int(r["gifts"]) + _n("regard", "gift_points")
	var done := _ok(d, text("gifted", {"heir": d.heir.name, "gold": GameText.num(gold), "town": r["name"]}))
	GameTownMemory.note(d, id, "gave")
	return done


static func service_error(d: GameDynasty, id: String) -> String:
	var why := court_error(d, id)
	if why != "":
		return why
	var next := int(courting(d, id).get("service", -1))
	if next >= 0 and _year(d) < next:
		return text("service_wait", {"year": GameText.num(next)})
	return ""


## A service: a fight at the edge of the town the heir stands in (`d.battle` is set; `after_fight` settles it).
static func serve(d: GameDynasty, id: String) -> Dictionary:
	var why := service_error(d, id)
	if why != "":
		return _no(why)
	var foes: Array = []
	for i in _n("service", "foes"):
		foes.append(GameSaga.era_foe(d))
	if d.start_encounter(foes, "", _f("service", "level_mult")) == null:
		return _no(text("busy"))
	var r := _court(d, id)
	r["service"] = _year(d) + _n("regard", "service_years")
	_put(d, "fight", {"id": id})
	return _ok(d, text("serving", {"heir": d.heir.name, "town": r["name"]}))


## A fight has been settled (GameDynasty.finish_battle): a service won is remembered. Nothing for any other fight.
static func after_fight(d: GameDynasty, result: String, msgs: Array) -> void:
	if not d.kingdom.has("fight"):
		return
	var f: Dictionary = d.kingdom["fight"]
	_put(d, "fight", {})
	if f.has("for"):   # a fight for a town of the house's
		if str(f["for"]) in GameLeague.FIGHTS:
			GameLeague.after_fight(d, f, result, msgs)
		elif str(f["for"]) in GameCrown.FIGHTS:
			GameCrown.after_fight(d, f, result, msgs)
		else:
			GameWatch.after_fight(d, f, result, msgs)
		return
	var r := courting(d, str(f["id"]))
	if r.is_empty():
		return
	r["service"] = _year(d) + _n("regard", "service_years")   # (counted from the end of the fight, whose own time has passed)
	var line := text("served_not", {"heir": d.heir.name, "town": r["name"]})
	if result == "victory":
		r["deeds"] = mini(100, int(r["deeds"]) + _n("regard", "service_points"))
		line = text("served", {"town": r["name"]})
	msgs.append(line)
	d._say(line)
	if result in ["victory", "fled"]:
		GameTownMemory.tell(d, msgs, str(f["id"]), "fought" if result == "victory" else "ran")


## Stops courting a town: what was given there is gone.
static func drop(d: GameDynasty, id: String) -> Dictionary:
	var r := courting(d, id)
	if r.is_empty() or _busy(d):
		return _no(text("busy"))
	_put(d, "regard", courted(d).filter(func(x): return str(x["id"]) != id))
	return _ok(d, text("dropped", {"town": r["name"]}))


# ---------------------------------------------------------------- the charter

static func price(d: GameDynasty, id: String) -> int:
	var base := _f("charter", "city_price" if bool(town(d, id).get("city", false)) else "price")
	return _gold(d, base * pow(_f("charter", "price_step"), float(holdings(d).size())))


## A name at the head of a sentence ("the Thieves' Guild" with its capital).
static func sentence(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


static func rank_name(rank_id: String) -> String:
	for r in GameFactions.data()["ranks"]:
		if str(r["id"]) == rank_id:
			return str(r["name"])
	return rank_id


## Whether the faction keeping a home town trusts the house enough (always so in a far town, which no faction keeps).
static func rank_met(d: GameDynasty, id: String) -> bool:
	return keeper(id) == "" or GameFactions.at_least(d, keeper(id), str(data()["charter"]["rank"]))


## Whether a town would sell its charter today, but for the gold.
static func trusted(d: GameDynasty, id: String) -> bool:
	return holdings(d).size() < _n("limits", "holdings") and regard(d, id) >= regard_need(d, id) and rank_met(d, id)


static func charter_error(d: GameDynasty, id: String) -> String:
	if _busy(d):
		return text("busy")
	if young_error(d) != "":
		return young_error(d)
	var t := town(d, id)
	if t.is_empty():
		return text("no_town")
	if holds(d, id):
		return text("held_already")
	if id in data()["not_for_sale"]:
		return text("not_sold", {"town": t["name"]})
	if holdings(d).size() >= _n("limits", "holdings"):
		return text("holdings_full", {"n": GameText.num(holdings(d).size())})
	if regard(d, id) < regard_need(d, id):
		return text("regard_short", {"n": GameText.num(regard_need(d, id))})
	if not rank_met(d, id):
		return text("rank_short", {"faction": sentence(GameFactions.name_of(keeper(id))), "rank": rank_name(str(data()["charter"]["rank"]))})
	if d.heir.gold < price(d, id):
		return text("gold_short", {"gold": GameText.num(price(d, id))})
	return ""


## Buys the charter of the town the heir stands in: it is the house's from now on.
static func buy(d: GameDynasty, id: String) -> Dictionary:
	var why := charter_error(d, id)
	if why != "":
		return _no(why)
	var t := town(d, id)
	var cost := price(d, id)
	var rival := rival_of(d, id)
	d.heir.gold -= cost
	_put(d, "regard", courted(d).filter(func(r): return str(r["id"]) != id))
	_put(d, "holdings", holdings(d) + [{"id": id, "kind": "town", "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "since": _year(d), "paid": cost,
		"homes": homes_of(t), "order": _n("order", "start"), "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}])
	GameLeague.on_held(d, id)
	if d.kingdom_gen <= 0:
		d.kingdom_gen = CURRENT
	if bool(t["far"]):
		d.far_at = id
	var out := _ok(d, text("chartered", {"heir": d.heir.name, "town": t["name"], "gold": GameText.num(cost), "house": d.dynasty_name}))
	var office := GameSaga.office_in(d, id)
	if office != "" and GameSaga.end_office(d, id):
		d._say(text("office_thanks", {"heir": d.heir.name, "office": office}))
	if rival != "":
		GameRivals.shift(d, rival, _n("charter", "rival_feeling"), "goal")
		d._say(text("rival_hurt", {"rival": GameRivals.house_name(d, rival), "town": t["name"]}))
	return out


## What giving a town up returns: part of what was paid for it, never scaled up. Its chest stays with it.
static func refund(h: Dictionary) -> int:
	return int(floor(float(h["paid"]) * _f("charter", "refund")))


static func give_up(d: GameDynasty, id: String) -> Dictionary:
	var h := holding(d, id)
	if h.is_empty() or _busy(d):
		return _no(text("busy"))
	if shut_error(d, h) != "":
		return _no(shut_error(d, h))
	_leave(d, id)
	d.heir.gold += refund(h)
	if h.has("site"):
		return _ok(d, GameSettle.text("gave_up", {"heir": d.heir.name, "town": h["name"], "gold": GameText.num(refund(h))}))
	return _ok(d, text("gave_up", {"heir": d.heir.name, "town": h["name"], "gold": GameText.num(refund(h))}))


static func _leave(d: GameDynasty, id: String) -> void:
	_put(d, "holdings", holdings(d).filter(func(h): return str(h["id"]) != id))
	if d.far_at == id:
		d.far_at = OUT
	for p in _parts_with("on_leave"):
		p.on_leave(d, id)


# ---------------------------------------------------------------- holding a town

static func tax_def(id: String) -> Dictionary:
	for t in data()["tax"]:
		if str(t["id"]) == id:
			return t
	return tax_def("fair") if id != "fair" else {}


## How many towns the heir can look after.
static func watches(d: GameDynasty) -> int:
	return _n("watch", "base") + _n("watch", "per_hall") * GameHouse.level(d, "hall")


## Whether a holding is looked after: by a governor of the family (GameCrown), or by the heir, who minds the others held longest first.
static func watched(d: GameDynasty, h: Dictionary) -> bool:
	if not d.kingdom.has("crown"):
		return holdings(d).find(h) < watches(d)
	if GameCrown.governed(d, str(h["id"])):
		return true
	return holdings(d).filter(func(t): return t == h or not GameCrown.governed(d, str(t["id"]))).find(h) < watches(d)


## What a holding pays in a year: its homes' dues, what trade with other towns brings it (GameLeague), and in the capital what the towns sworn
## to the crown pay (GameCrown).
static func dues(d: GameDynasty, h: Dictionary) -> int:
	var gold := own_dues(d, h)
	return gold + GameLeague.trade_gold(d, h, gold) + GameCrown.tribute(d, h)


## What a holding's homes pay in a year, a market's gold with it (trade takes its share of both: goods change hands where there is a market).
static func own_dues(d: GameDynasty, h: Dictionary) -> int:
	return dues_at(d, h, _n("dues", "per_home") + GameWorks.per_home(h))


## What a holding's homes pay in a year at `rate` gold each (GameWorks: what a market adds).
static func dues_at(d: GameDynasty, h: Dictionary, rate: int) -> int:
	if GameWatch.occupied(h):
		return 0
	var m := minf(_f("dues", "order_top"), _f("dues", "order_base") + float(h["order"]) / 100.0)
	return int(round(float(rate) * float(h["homes"]) * float(tax_def(str(h["tax"]))["dues"]) * m * (1.0 if watched(d, h) else _f("watch", "pay")) * GameCrown.dues_mult(d) * GameData.enemy_scale(d.gen)))


static func reeve(d: GameDynasty) -> int:
	return _gold(d, _f("dues", "reeve"))


## What a holding's own reeve costs in a year: none while a settlement is too small to keep one (GameSettle).
static func reeve_of(d: GameDynasty, h: Dictionary) -> int:
	return 0 if GameSettle.no_reeve(h) else reeve(d)


## The order a holding will have after another year like this one.
static func order_after(d: GameDynasty, h: Dictionary) -> int:
	var o := int(move_toward(float(h["order"]), _f("order", "rest") + float(GameWorks.total(h, "rest") + GameCrown.rest(d)), _f("order", "drift")))
	o += int(tax_def(str(h["tax"]))["order"])
	if not watched(d, h):
		o += _n("watch", "order")
	elif GameCrown.governed(d, str(h["id"])):
		o += int(GameCrown.data()["governor"]["order"])
	return clampi(o, 0, 100)


static func order_word(o: int) -> String:
	if o < _n("order", "low"):
		return text("order_bad")
	if o < _n("order", "restless"):
		return text("order_low")
	return text("order_mid" if o < _n("order", "content") else "order_high")


static func set_tax(d: GameDynasty, id: String, tax: String) -> Dictionary:
	var h := holding(d, id)
	if h.is_empty() or _busy(d) or not data()["tax"].any(func(t): return str(t["id"]) == tax):
		return _no(text("busy"))
	if shut_error(d, h) != "":
		return _no(shut_error(d, h))
	h["tax"] = tax
	return _ok(d, text("tax_told", {"town": h["name"], "name": str(tax_def(tax)["name"]).to_lower()}))


## Sets the house's share of what a town has left at the year's end (a percentage of the data's).
static func set_share(d: GameDynasty, id: String, pct: int) -> Dictionary:
	var h := holding(d, id)
	if h.is_empty() or _busy(d) or not data()["shares"].any(func(s): return int(s) == pct):
		return _no(text("busy"))
	if shut_error(d, h) != "":
		return _no(shut_error(d, h))
	if pct > GameCrown.share_top(d):
		return _no(GameCrown.text("law_share", {"law": GameCrown.law(d)["name"], "pct": GameText.num(GameCrown.share_top(d))}))
	h["share"] = pct
	return {"ok": true, "message": text("share_told", {"town": h["name"]})}


static func chest_gold(d: GameDynasty) -> int:
	return _gold(d, float(data()["chest_gold"]))


static func put_error(d: GameDynasty, id: String) -> String:
	if _busy(d) or not holds(d, id):
		return text("busy")
	if shut_error(d, holding(d, id)) != "":
		return shut_error(d, holding(d, id))
	return "" if d.heir.gold >= chest_gold(d) else text("gold_short", {"gold": GameText.num(chest_gold(d))})


## Puts gold of the purse in a town's chest: one way, there is no taking it out.
static func put_in(d: GameDynasty, id: String) -> Dictionary:
	var why := put_error(d, id)
	if why != "":
		return _no(why)
	var h := holding(d, id)
	d.heir.gold -= chest_gold(d)
	h["chest"] = mini(GOLD_MAX, int(h["chest"]) + chest_gold(d))
	return _ok(d, text("put_in", {"heir": d.heir.name, "gold": GameText.num(chest_gold(d)), "town": h["name"]}))


static func feast_gold(d: GameDynasty) -> int:
	return _gold(d, _f("order", "feast_gold"))


## Whether a town's own chest can pay for its feast (else the heir's purse does).
static func chest_pays(d: GameDynasty, h: Dictionary) -> bool:
	return int(h["chest"]) >= feast_gold(d)


static func feast_error(d: GameDynasty, id: String) -> String:
	var h := holding(d, id)
	if _busy(d) or h.is_empty():
		return text("busy")
	if shut_error(d, h) != "":
		return shut_error(d, h)
	if int(h["feast"]) == _year(d):
		return text("feast_done")
	if int(h["order"]) >= 100:
		return text("feast_top")
	if not chest_pays(d, h) and d.heir.gold < feast_gold(d):
		return text("gold_short", {"gold": GameText.num(feast_gold(d))})
	return ""


static func feast(d: GameDynasty, id: String) -> Dictionary:
	var why := feast_error(d, id)
	if why != "":
		return _no(why)
	var h := holding(d, id)
	if chest_pays(d, h):
		h["chest"] = int(h["chest"]) - feast_gold(d)
	else:
		d.heir.gold -= feast_gold(d)
	h["order"] = clampi(int(h["order"]) + _n("order", "feast"), 0, 100)
	h["feast"] = _year(d)
	return _ok(d, text("feasted", {"town": h["name"]}))


# ---------------------------------------------------------------- years, heirs, prices

## Each whole year in each holding: the dues, the order, and whether the town has had enough. One loop over at most eight holdings.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if d.kingdom.is_empty() or holdings(d).is_empty() or years <= 0.0 or d.state != "life" or d.heir == null:
		return
	var told: Array = []
	var end := d.world.year
	var first := int(floor(end - years)) + 1
	for y in range(first, int(floor(end)) + 1):
		var purse := 0
		var lost: Array = []
		var minded := {}   # who is looked after this year, settled before any town leaves
		for h in holdings(d):
			minded[str(h["id"])] = [dues(d, h), order_after(d, h)]
		for h in holdings(d):
			if GameWatch.occupied(h):   # (it pays nothing, costs nothing and hears nobody)
				continue
			var left: int = int(minded[str(h["id"])][0]) - reeve_of(d, h)
			var order: int = minded[str(h["id"])][1]
			var wage := GameWatch.wages(d, h)   # the watch is paid before the house has its share
			if wage > 0:
				var met := left + int(h["chest"]) >= wage
				left -= wage if met else 0
				GameWatch.paid(h, met, told)
			if left >= 0:
				var share := left * GameCrown.share_of(d, h) / 100
				purse += share
				h["chest"] = mini(GOLD_MAX, int(h["chest"]) + left - share)
			elif int(h["chest"]) + left >= 0:
				h["chest"] = int(h["chest"]) + left
			else:
				h["chest"] = 0
				order -= _n("dues", "short_order") if GameWorks.total(h, "stores") == 0 else 0   # (a granary feeds it: GameWorks)
				told.append(text("year_short", {"town": h["name"]}))
			h["order"] = clampi(order, 0, 100)
			for p in _parts_with("on_year"):
				p.on_year(d, h, y, told)
			if d.heir.age - (end - float(y)) >= float(ADULT) and not GameCrown.is_back(d, str(h["id"])) and has_had_enough(h, told):   # (the elders' years do not count: see young_error; nor do those of a town held back)
				lost.append(h)
		for h in lost:
			_leave(d, str(h["id"]))
			told.append(worded(h, "lost", {"town": h["name"], "house": d.dynasty_name}))
		for p in _parts_with("on_realm_year"):
			p.on_realm_year(d, y, first, told)
		if purse > 0:
			d.heir.gold += purse
			told.append(text("year_share", {"gold": GameText.num(purse)}))
	for m in told:
		msgs.append(m)
		d._say(m)


## The losing rule, all of it here: a town whose order stays below `low` for `lost_after` years running takes its charter back. Each such
## year is told (and the panel warns: `warning`). Returns whether the town leaves the house now.
static func has_had_enough(h: Dictionary, told: Array) -> bool:
	if int(h["order"]) >= _n("order", "low"):
		h["low"] = 0
		return false
	h["low"] = int(h["low"]) + 1
	if int(h["low"]) >= _n("order", "lost_after"):
		return true
	told.append(worded(h, "year_low", {"town": h["name"], "n": GameText.num(int(h["low"])), "max": GameText.num(_n("order", "lost_after"))}))
	return false


## What the panel says of a town near taking its charter back ("" while it is not).
static func warning(h: Dictionary) -> String:
	if int(h["order"]) >= _n("order", "low") and int(h["low"]) == 0:
		return ""
	return worded(h, "card_warn" if int(h["low"]) > 0 else "card_warn_first", {"town": h["name"], "low": GameText.num(_n("order", "low")), "n": GameText.num(int(h["low"])), "max": GameText.num(_n("order", "lost_after"))})


## A new heir (GameDynasty.choose_heir): every holding passes whole, a little less sure of its lord.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	d.far_at = ""   # (a new heir starts at home)
	if d.kingdom.is_empty() or holdings(d).is_empty():
		return
	for h in holdings(d):
		h["order"] = clampi(int(h["order"]) + _n("order", "succession"), 0, 100)
	var line := text("heir_new" if c.age >= float(ADULT) else "heir_young", {"age": GameText.num(ADULT), "heir": c.name, "title": title(c), "n": GameText.num(_n("order", "succession"))})
	msgs.append(line)   # (choose_heir tells the journal)
	for p in _parts_with("on_succession"):
		p.on_succession(d, c, msgs)


## A line of the losing rule for a holding, in a settlement's own words where it has them.
static func worded(h: Dictionary, key: String, vals: Dictionary) -> String:
	return GameSettle.text(key, vals) if h.has("site") and GameSettle.data()["text"].has(key) else text(key, vals)


static func title(c: GameHeir) -> String:
	return text("lady" if c.sex == GameSex.FEMALE else "lord")


## Where the prices the heir pays are asked: the town of the text game, unless the open world says they are out in the far world.
static func price_place(d: GameDynasty) -> String:
	return d.far_at if d.far_at != "" else d.world.location


## The open world tells where the heir is (GameSandbox.refresh, each step; at most fourteen distances): `far_at` is the far town of the house's,
## or one it deals with, they stand in, OUT anywhere else in the far world, "" at home. Never saved.
static func note_at(d: GameDynasty, x: int, z: int) -> void:
	if d.kingdom.is_empty():
		return
	d.far_at = ""
	for h in holdings(d):   # (a settlement of the house's own is a place too, on the home map as well)
		if h.has("site") and Vector2(x - int(h["x"]), z - int(h["z"])).length() <= float(GameSettle.data()["ground"]):
			d.far_at = str(h["id"])
			return
	if GameWorldGen.in_home(x, z):
		return
	d.far_at = OUT
	var reach := float(GameFarPlaces.data()["kinds"]["town"]["radius"])
	for h in holdings(d):
		var away := Vector2(x - int(h["x"]), z - int(h["z"])).length()
		if away <= reach or (away <= reach * 2.0 and away <= GameWalls.radius(str(h["id"]))):   # (a planned wall may stand further out)
			d.far_at = str(h["id"])
			return
	for p in GameLeague.pacts(d):   # (a far town the house deals with: whoever calls there has no ride to make)
		if GameFarTravel.is_far_town(str(p["id"])) and Vector2(x - int(p["x"]), z - int(p["z"])).length() <= reach:
			d.far_at = str(p["id"])
			return


## What the kingdom does to one of the game's numbers (GameWorldEvents.mult): 1.0 exactly with none. All its price cuts together are at
## most `discount`.
static func mult(d: GameDynasty, key: String) -> float:
	if d.kingdom.is_empty():
		return 1.0
	var m := 1.0
	var off := float(data()["discount"])
	if key == "price_mult" and rules(d, price_place(d)):
		m = 1.0 - off
	for p in _parts_with("mult"):
		m *= float(p.mult(d, key))
	return maxf(m, 1.0 - off) if key == "price_mult" else m


## A price in a town of the house's, never below what a shop there would pay for the same thing: the owner's discount on top of every
## other one opens no trade with itself. `at_best` is asked only then. Any other price is left as it is.
static func fair_price(d: GameDynasty, gold: int, at_best: Callable) -> int:
	if d.kingdom.is_empty() or not rules(d, price_place(d)):
		var kind := GameTownMemory.price_mult(d)   # (nor does what a grateful town takes off open one: up to what it was without that)
		return gold if kind >= 1.0 else maxi(gold, mini(int(at_best.call()), int(roundf(float(gold) / kind))))
	return maxi(gold, int(at_best.call()))


# ---------------------------------------------------------------- the town's voice

## What a person of a town of the house's adds when the heir talks to them, a hash `h` choosing (GameTalk): "" with no kingdom, in any
## other town, and some of the time.
static func say(d: GameDynasty, who: Dictionary, h: int) -> String:
	if d.kingdom.is_empty() or young_error(d) != "" or str(who.get("creature", "")) != "" or bool(who.get("asleep", false)):
		return ""
	var t := holding(d, str(who.get("place", "")))
	if t.is_empty() or GameWatch.occupied(t) or h % 100 >= int(data()["say_percent"]):
		return ""
	var word := "greet"
	if int(t["order"]) < _n("order", "restless"):
		word = "greet_low"
	elif int(t["order"]) >= _n("order", "content"):
		word = "greet_high"
	var lines: Array = GameWatch.talk(d, t)
	if lines.is_empty():
		lines = data()[word]
	return str(lines[(h / 100) % lines.size()]).format({"title": GameCrown.title(d) if GameCrown.crowned(d) else title(d.heir), "town": t["name"]})


# ---------------------------------------------------------------- saving and loading

## The state as it is saved: the later stages' parts of each holding in one order, whichever was written first.
static func saved(state: Dictionary) -> Dictionary:
	for h in state.get("holdings", []):
		if h.has("watch") and h.has("works"):
			var w: Dictionary = h["works"]
			h.erase("works")
			h["works"] = w
	return state



## A saved `kingdom_gen` made safe; a house that holds a town is never without one.
static func load_gen(v: Variant, state: Dictionary) -> int:
	return GameLoad.whole(v, 0, 0, CURRENT) if not state.has("holdings") else GameLoad.whole(v, 1, 1, CURRENT)


## A saved kingdom, checked: holdings and courted towns of this world, each once, within the limits, every number whole and in its bounds.
## Anything damaged falls to a safe value or is left out. (GameDynasty.from_dict lets the fight go when no battle came back with the save.)
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var held: Array = []
	var seen := {}
	for e in GameLoad.dicts(v.get("holdings")):
		var h := _load_place(e, seen)
		var site := GameSettle.load_site(e)   # ({} for anything but a settlement whole enough to keep)
		if h.is_empty() or held.size() >= _n("limits", "holdings") or GameLoad.text(e.get("kind")) != (GameSettle.KIND if not site.is_empty() else "town") or GameSettle.is_own(h["id"]) == site.is_empty():
			continue
		seen[h["id"]] = true
		held.append({"id": h["id"], "kind": "town" if site.is_empty() else GameSettle.KIND, "name": h["name"], "x": h["x"], "z": h["z"], "arch": h["arch"], "since": GameLoad.whole(e.get("since"), 0, 0), "paid": GameLoad.whole(e.get("paid"), 0, 0, GOLD_MAX),
			"homes": GameLoad.whole(e.get("homes"), _n("charter", "homes"), 1, 200) if site.is_empty() else GameLoad.whole(e.get("homes"), 0, 0, GameSettle.homes_max(site)), "order": GameLoad.whole(e.get("order"), _n("order", "start"), 0, 100),
			"low": GameLoad.whole(e.get("low"), 0, 0, _n("order", "lost_after") - 1), "tax": str(tax_def(GameLoad.text(e.get("tax")))["id"]), "share": _load_share(e.get("share")),
			"chest": GameLoad.whole(e.get("chest"), 0, 0, GOLD_MAX), "feast": GameLoad.whole(e.get("feast"), -1, -1)})
		if not site.is_empty():
			held[-1]["site"] = site
		for p in _parts_with("load_part"):
			p.load_part(e, held[-1])
	var regards: Array = []
	for e in GameLoad.dicts(v.get("regard")):
		var r := _load_place(e, seen)
		if r.is_empty() or regards.size() >= _n("limits", "courted") or GameSettle.is_own(r["id"]):
			continue
		seen[r["id"]] = true
		regards.append({"id": r["id"], "name": r["name"], "x": r["x"], "z": r["z"], "arch": r["arch"], "gifts": GameLoad.whole(e.get("gifts"), 0, 0, _n("regard", "gift_max")),
			"year": GameLoad.whole(e.get("year"), 0, 0), "given": GameLoad.whole(e.get("given"), 0, 0, _n("regard", "gift_year")), "deeds": GameLoad.whole(e.get("deeds"), 0, 0, 100),
			"service": GameLoad.whole(e.get("service"), -1, -1)})
	if not held.is_empty():
		out["holdings"] = held
	if not regards.is_empty():
		out["regard"] = regards
	var threat := GameWatch.load_threat(v.get("threat"), held)
	if not threat.is_empty():
		out["threat"] = threat
	var watch_fight := GameWatch.load_fight(GameLoad.dict(v.get("fight")), held)
	if not watch_fight.is_empty():
		out["fight"] = watch_fight
	var pacts := GameLeague.load_pacts(v.get("pacts"), held)
	if not pacts.is_empty():
		out["pacts"] = pacts
	var asked := GameLeague.load_request(v.get("request"), pacts)
	if not asked.is_empty():
		out["request"] = asked
	var league_fight := GameLeague.load_fight(GameLoad.dict(v.get("fight")), pacts)
	if not league_fight.is_empty():
		out["fight"] = league_fight
	var crown := GameCrown.load_crown(v.get("crown"), held, pacts)
	if not crown.is_empty():
		out["crown"] = crown
	var crown_fight := GameCrown.load_fight(GameLoad.dict(v.get("fight")), crown)
	if not crown_fight.is_empty():
		out["fight"] = crown_fight
	var fight := GameLoad.text(GameLoad.dict(v.get("fight")).get("id"))
	if not out.has("fight") and regards.any(func(r): return r["id"] == fight):
		out["fight"] = {"id": fight}
	return out


## The place of a saved entry: {id, name, x, z, arch}, {} when it is no town of the world, already there, or one never sold (unless `any`).
static func _load_place(e: Dictionary, seen: Dictionary, any: bool = false) -> Dictionary:
	var id := GameLoad.text(e.get("id"))
	if seen.has(id) or (id in data()["not_for_sale"] and not any):
		return {}
	if GameSettle.is_own(id):   # (its tile is its id's, whatever the save says)
		var at := GameSettle.tile_of(id)
		if GameWorldGen.is_nowhere(at) or not GameWorldGen.in_world(at.x, at.y) or id != GameSettle.id_of({"x": at.x, "z": at.y}):
			return {}
		var own := GameSettle.clean_name(GameLoad.text(e.get("name")))
		return {"id": id, "name": own if own != "" else GameSettle.text("unnamed"), "x": at.x, "z": at.y, "arch": ""}
	if not GameFarTravel.is_far_town(id):
		if id not in GameTown.towns():
			return {}
		var a := GameWorldGen.anchor(id)
		return {"id": id, "name": str(GameWorld.place(id).get("name", id)), "x": int(a["x"]), "z": int(a["z"]), "arch": id}
	if not GameLoad.is_num(e.get("x")) or not GameLoad.is_num(e.get("z")):
		return {}
	var x := GameLoad.whole(e["x"])
	var z := GameLoad.whole(e["z"])
	if not GameWorldGen.in_world(x, z) or GameWorldGen.in_home(x, z):
		return {}
	var name := GameLoad.text(e.get("name")).replace("\n", " ").strip_edges().substr(0, _n("limits", "name"))
	return {"id": id, "name": name if name != "" else id, "x": x, "z": z, "arch": GameLoad.text(e.get("arch")).substr(0, 24)}


static func _load_share(v: Variant) -> int:
	var n := GameLoad.whole(v, 0)
	return n if data()["shares"].any(func(s): return int(s) == n) else 0


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["limits", "regard", "service", "charter", "not_for_sale", "dues", "tax", "shares", "order", "watch", "discount", "chest_gold", "say_percent", "banner", "text", "greet", "greet_low", "greet_high"]:
		if not d.has(k):
			out.append("kingdom.json has no %s" % k)
	if not out.is_empty():
		return out
	var r: Dictionary = d["regard"]
	if int(r["gift_max"]) >= int(r["need"]):
		out.append("kingdom.json: gifts alone must not reach the regard a charter needs (gift_max, need)")
	if int(r["need_rival"]) < int(r["need"]) or int(r["need_rival"]) > 100:
		out.append("kingdom.json: need_rival must lie between need and 100")
	if int(r["gift_points"]) <= 0 or int(r["gift_gold"]) <= 0 or int(r["service_years"]) < 1:
		out.append("kingdom.json: a gift needs gold and points, and a service a wait")
	if int(d["limits"]["holdings"]) < 1 or int(d["limits"]["courted"]) < 1:
		out.append("kingdom.json: limits must be at least 1")
	var c: Dictionary = d["charter"]
	if float(c["price"]) <= 0.0 or float(c["city_price"]) < float(c["price"]) or float(c["price_step"]) < 1.0:
		out.append("kingdom.json: a charter needs a price, a city's no lower, and price_step at least 1")
	if float(c["refund"]) < 0.0 or float(c["refund"]) > 0.4:
		out.append("kingdom.json: refund must be between 0 and 0.4, or giving a town up would pay")
	if rank_name(str(c["rank"])) == str(c["rank"]):
		out.append("kingdom.json: unknown faction rank '%s'" % c["rank"])
	if int(c["homes"]) < 1 or int(c["city_homes"]) < 1:
		out.append("kingdom.json: homes must be at least 1")
	for id in d["not_for_sale"]:
		if str(GameWorld.place(str(id)).get("type", "")) != "town":
			out.append("kingdom.json: not_for_sale '%s' is no town" % id)
	var taxes: Array = d["tax"].map(func(t): return str(t["id"]))
	if "fair" not in taxes:
		out.append("kingdom.json: tax needs 'fair'")
	for t in d["tax"]:
		if float(t["dues"]) <= 0.0 or str(t.get("name", "")) == "":
			out.append("kingdom.json: tax '%s' needs a name and dues above 0" % t["id"])
	if 0 not in d["shares"].map(func(s): return int(s)) or d["shares"].any(func(s): return int(s) < 0 or int(s) > 50):
		out.append("kingdom.json: shares must hold 0 and be at most 50")
	var o: Dictionary = d["order"]
	if int(o["low"]) >= int(o["start"]) or int(o["lost_after"]) < 2 or int(o["drift"]) < 0 or int(o["rest"]) < int(o["low"]):
		out.append("kingdom.json: a town must start and rest above order.low, and warn at least a year before it leaves (lost_after 2 or more)")
	if float(d["watch"]["pay"]) <= 0.0 or float(d["watch"]["pay"]) > 1.0:
		out.append("kingdom.json: watch.pay must be above 0 and at most 1")
	if float(d["discount"]) < 0.0 or float(d["discount"]) > 0.05:
		out.append("kingdom.json: discount must be at most 0.05")
	for k in ["greet", "greet_low", "greet_high"]:
		if (d[k] as Array).is_empty():
			out.append("kingdom.json: %s needs a line" % k)
	for k in ["plain", "metal"]:
		if not Color.html_is_valid(str(d["banner"][k])):
			out.append("kingdom.json: banner.%s is no colour" % k)
	for p in _parts_with("validate"):
		out.append_array(p.validate())
	return out
