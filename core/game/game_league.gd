## The kingdom, stage 5: Alliances (data/world/league.json; the section ui/play/kingdom_league.gd of the Kingdom panel). The house deals with
## towns it does not hold: an envoy, a call in person or a need met raises the BOND (0 to 100); a trade pact brings a little to the nearest
## town of the house's, and an ally's riders stand with a threatened one (GameWatch.stood), and allies ask for help in turn.
## STATE: `kingdom.pacts`, at most `limits.pacts` of {id, name, x, z, arch, bond, kind (KINDS), since (the year it became that), seen (the last
## year of any contact), sent, called, met (the years of the last envoy, call and need), aid (the year its riders last rode), rides (the town
## they stand with now), until (broken: the year it is forgotten)}, and `kingdom.request`, the one thing asked: {id, event, n, year (it was
## asked), last (the year of the last one)}. Whole numbers, -1 for never, always in the order of BLANK and NO_REQUEST.
## What a town is like (`profile`: temper, ruler, need) is a hash of the seed, its id and the year, kept nowhere, so towns nobody deals with
## have no state and no work: a year visits the pacts and nothing else (`visits` counts them, for the test).
## THE RULES ARE THOSE OF `kingdom_gen` LAWS (3); a house on fewer has none of it until it adopts them. No die of the dynasty's is drawn.
## MONEY: a pact's income is capped (`trade.top`) under what its bond costs to keep, and goes to a town's chest; nothing given ever comes back.
## A broken pact keeps its place in the list and waits, and a town let go without one starts from its first bond, which its bond never sinks
## under: there is nothing to gain by breaking off and beginning again. One kingdom event a year at most (`_may_ask`), hosts first.
class_name GameLeague
extends RefCounted

const PATH := "res://data/world/league.json"
const LAWS := 3
const KINDS := ["met", "trade", "ally", "broken"]
const HOWS := ["gold", "goods", "ride", "refuse"]   # what an event's outcome `aid_ally` may be
const FIGHTS := ["need", "ask"]   # what a fight of the kingdom's may be for here (`kingdom.fight.for`)
const BLANK := {"bond": 0, "kind": "met", "since": 0, "seen": -1, "sent": -1, "called": -1, "met": -1, "aid": -1, "rides": "", "until": -1}
const NO_REQUEST := {"id": "", "event": "", "n": 0, "year": -1, "last": -1}

static var visits := 0   # how many pacts the years have looked at
static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _n(part: String, key: String) -> int:
	return int(data()[part][key])


static func _f(part: String, key: String) -> float:
	return float(data()[part][key])


static func _num(n: int) -> String:
	return GameText.num(n)


static func laws(d: GameDynasty) -> bool:
	return d.kingdom_gen >= LAWS


# ---------------------------------------------------------------- the state

static func pacts(d: GameDynasty) -> Array:
	return GameKingdom._list(d, "pacts")


static func pact(d: GameDynasty, id: String) -> Dictionary:
	for p in pacts(d):
		if str(p["id"]) == id:
			return p
	return {}


static func trades(p: Dictionary) -> bool:
	return str(p.get("kind", "")) in ["trade", "ally"]


static func request(d: GameDynasty) -> Dictionary:
	return d.kingdom.get("request", NO_REQUEST)


static func _put_request(d: GameDynasty, id: String, event: String, n: int, year: int, last: int) -> void:
	GameKingdom._put(d, "request", {} if id == "" and last < 0 else {"id": id, "event": event, "n": n, "year": year, "last": last})


static func _shift(p: Dictionary, by: int) -> void:
	p["bond"] = clampi(int(p["bond"]) + by, 0, 100)


static func _dice(parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(parts)
	return r


static func _pick(weights: Dictionary, r: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var x := r.randf() * total
	for k in weights:
		x -= float(weights[k])
		if x < 0.0:
			return str(k)
	return str(weights.keys().back())


# ---------------------------------------------------------------- what a town is like

## A town's temper, the same for ever: a key of the data's `tempers`.
static func temper(d: GameDynasty, id: String) -> String:
	var all: Array = data()["tempers"].keys()
	return str(all[_dice([d.seed_value, "league_temper", id]).randi() % all.size()])


## What a town is like in the year `y`: {temper, start, title, ruler, need}. A pure function: nothing of it is kept.
static func profile(d: GameDynasty, id: String, y: int = -1) -> Dictionary:
	var year := y if y >= 0 else GameKingdom._year(d)
	var t := temper(d, id)
	var def: Dictionary = data()["tempers"][t]
	var r := _dice([d.seed_value, "league", id])
	var span := int(data()["ruler_years"])
	var who := _dice([d.seed_value, "league_ruler", id, (year + r.randi() % span) / span])
	var given: Array = GameData.names["given"]
	var sur: Array = GameData.names["surnames"]
	return {"temper": t, "start": int(def["start"]), "title": str(def["title"]), "ruler": "%s %s" % [given[who.randi() % given.size()], sur[who.randi() % sur.size()]],
		"need": _pick(def["needs"], _dice([d.seed_value, "league_need", id, year / _n("bond", "need_years")]))}


## A town's place for the record: {id, name, x, z, arch}, {} for none. The family's own notes come first, so no far block is made for it.
static func _place(d: GameDynasty, id: String) -> Dictionary:
	var p := pact(d, id)
	if p.is_empty():
		p = GameFarTravel.record(d, id)
	if p.is_empty():
		p = GameKingdom.town(d, id)
	return {} if p.is_empty() else {"id": id, "name": str(p["name"]), "x": int(p["x"]), "z": int(p["z"]), "arch": str(p.get("arch", ""))}


## Whether somebody of the family has been to a town (`place`: the one the heir stands in).
static func known(d: GameDynasty, id: String, place: String = "") -> bool:
	if id == place or not GameKingdom.courting(d, id).is_empty():
		return true
	if GameFarTravel.is_far_town(id):
		return int(GameFarTravel.record(d, id).get("v", 0)) == 1
	return id in GameTown.towns() and (id in d.world.visited or id == d.world.location)


## The towns the family knows and could begin to deal with, those nearest its own towns first ({id, name, x, z, arch}, at most `shown`).
## For the panel: it goes through the family's record once, when it is drawn.
static func others(d: GameDynasty) -> Array:
	var out: Array = []
	var ids: Array = GameTown.towns().filter(func(t): return not GameSettle.is_own(str(t)) and not GameFarTravel.is_far_town(str(t)))
	ids.append_array(d.far_known.filter(func(r): return str(r["type"]) == "town").map(func(r): return r["id"]))
	for id in ids:
		if known(d, str(id)) and pact(d, str(id)).is_empty() and not GameKingdom.holds(d, str(id)):
			var p := _place(d, str(id))
			p["far"] = _away(d, p)
			out.append(p)
	out.sort_custom(func(a, b): return a["far"] < b["far"] or (a["far"] == b["far"] and a["id"] < b["id"]))
	return out.slice(0, _n("limits", "shown"))


## The square of the way from a place to the nearest town of the house's.
static func _away(d: GameDynasty, p: Dictionary) -> int:
	var best := 1 << 60
	for h in GameKingdom.holdings(d):
		best = mini(best, _way(p, h))
	return best


static func _way(p: Dictionary, h: Dictionary) -> int:
	var dx := int(p["x"]) - int(h["x"])
	var dz := int(p["z"]) - int(h["z"])
	return dx * dx + dz * dz


# ---------------------------------------------------------------- dealing with a town

## Why nothing can be said to a town now ("" when it can). `place` is the town the heir stands in.
static func deal_error(d: GameDynasty, id: String, place: String = "") -> String:
	if waiting(d) != "":
		return text("answer_first", {"town": pact(d, waiting(d))["name"]})
	if GameKingdom._busy(d) or not laws(d):
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	if GameKingdom.holdings(d).is_empty():
		return text("no_town")
	if GameSettle.is_own(id):
		return text("own_kind")
	if GameKingdom.holds(d, id):
		return text("own", {"town": GameKingdom.holding(d, id)["name"]})
	var p := pact(d, id)
	if not p.is_empty():
		return text("broken_shut", {"town": p["name"], "year": _num(int(p["until"]))}) if str(p["kind"]) == "broken" else ""
	if not known(d, id, place) or _place(d, id).is_empty():
		return text("unknown")
	return text("full", {"n": _num(pacts(d).size())}) if pacts(d).size() >= _n("limits", "pacts") else ""


## The record of a town the house begins to deal with, at the bond its temper gives.
static func _open(d: GameDynasty, id: String) -> Dictionary:
	var p := pact(d, id)
	if p.is_empty():
		p = _place(d, id).merged(BLANK)
		p["bond"] = int(profile(d, id)["start"])
		p["since"] = GameKingdom._year(d)
		GameKingdom._put(d, "pacts", pacts(d) + [p])
	return p


## The record of a town for a card: the house's own, or what it would begin with.
static func view(d: GameDynasty, id: String) -> Dictionary:
	var p := pact(d, id)
	return p if not p.is_empty() else _place(d, id).merged(BLANK.merged({"bond": int(profile(d, id)["start"]), "since": GameKingdom._year(d)}, true))


static func _touch(d: GameDynasty, p: Dictionary, key: String, by: int) -> void:
	var y := GameKingdom._year(d)
	p["seen"] = y
	if key != "":
		p[key] = y
	_shift(p, by)


static func envoy_gold(d: GameDynasty) -> int:
	return GameKingdom._gold(d, _f("bond", "envoy_gold"))


static func call_gold(d: GameDynasty) -> int:
	return GameKingdom._gold(d, _f("bond", "call_gold"))


static func _can_pay(d: GameDynasty, gold: int) -> String:
	return "" if d.heir.gold >= gold else text("gold_short", {"gold": _num(gold)})


static func envoy_error(d: GameDynasty, id: String, place: String = "") -> String:
	var why := deal_error(d, id, place)
	if why != "":
		return why
	return text("envoy_year") if int(pact(d, id).get("sent", -1)) == GameKingdom._year(d) else _can_pay(d, envoy_gold(d))


## Sends an envoy from the house, wherever the heir is.
static func envoy(d: GameDynasty, id: String, place: String = "") -> Dictionary:
	var why := envoy_error(d, id, place)
	if why != "":
		return GameKingdom._no(why)
	d.heir.gold -= envoy_gold(d)
	var p := _open(d, id)
	_touch(d, p, "sent", _n("bond", "envoy"))
	return GameKingdom._ok(d, text("sent", {"house": d.dynasty_name, "town": p["name"], "bond": _num(int(p["bond"]))}))


static func call_error(d: GameDynasty, id: String, place: String) -> String:
	var why := deal_error(d, id, place)
	if why != "":
		return why
	if place != id:
		return text("call_far", {"town": _place(d, id)["name"]})
	return text("call_year", {"heir": d.heir.name}) if int(pact(d, id).get("called", -1)) == GameKingdom._year(d) else _can_pay(d, call_gold(d))


## The heir calls on the town's ruler, with a gift, and hears a word of theirs.
static func call_on(d: GameDynasty, id: String, place: String) -> Dictionary:
	var why := call_error(d, id, place)
	if why != "":
		return GameKingdom._no(why)
	d.heir.gold -= call_gold(d)
	var p := _open(d, id)
	_touch(d, p, "called", _n("bond", "call"))
	var who := profile(d, id)
	var words: Array = data()["words"][who["temper"]]
	return GameKingdom._ok(d, text("called", {"heir": d.heir.name, "title": who["title"], "ruler": who["ruler"], "town": p["name"], "bond": _num(int(p["bond"])),
		"words": words[absi(hash([d.seed_value, "league_word", id, GameKingdom._year(d)])) % words.size()]}))


# ---------------------------------------------------------------- what it needs

static func need_def(d: GameDynasty, id: String) -> Dictionary:
	return data()["needs"][profile(d, id)["need"]]


static func need_text(d: GameDynasty, p: Dictionary) -> String:
	var n := need_def(d, str(p["id"]))
	return str(n["text"]).format({"town": p["name"], "n": _num(int(n.get("n", 0)))})


## The year a town will next say what it needs, -1 when it does now.
static func need_wait(d: GameDynasty, p: Dictionary) -> int:
	var next := int(p.get("met", -1)) + _n("bond", "need_years")
	return next if int(p.get("met", -1)) >= 0 and GameKingdom._year(d) < next else -1


## Goods as they are said ("24 oak").
static func goods(material: String, n: int) -> String:
	return "%s %s" % [_num(n), GameMaterials.name_of(material).to_lower()]


## What the stores would pay `n` of a material with ({ok, cost}): any wood or planks do for timber.
static func _stores(d: GameDynasty, material: String, n: int) -> Dictionary:
	if GameWoods.is_timber(material):
		return GameWoods.pay(d, {material: n})
	return {"ok": GameCraft.have(d, material) >= n, "cost": {material: n}, "have": GameCraft.have(d, material)}


static func _goods_error(d: GameDynasty, material: String, n: int) -> String:
	var pay := _stores(d, material, n)
	return "" if bool(pay["ok"]) else text("goods_short", {"goods": goods(material, n), "have": _num(int(pay["have"]))})


static func _give_goods(d: GameDynasty, material: String, n: int) -> void:
	var cost: Dictionary = _stores(d, material, n)["cost"]
	for m in cost:
		GameCraft.add_material(d, str(m), -int(cost[m]))


static func need_error(d: GameDynasty, id: String, place: String = "") -> String:
	var why := deal_error(d, id, place)
	if why != "":
		return why
	var wait := need_wait(d, pact(d, id))
	if wait >= 0:
		return text("need_wait", {"year": _num(wait)})
	var n := need_def(d, id)
	return _goods_error(d, str(n["material"]), int(n["n"])) if n.has("material") else ""


## Meets a town's need: goods go from the stores at once; a danger is a ride there (none when the heir stands in it) and a fight, which
## `after_fight` settles.
static func meet(d: GameDynasty, id: String, place: String = "") -> Dictionary:
	var why := need_error(d, id, place)
	if why != "":
		return GameKingdom._no(why)
	var n := need_def(d, id)
	var p := _open(d, id)
	if n.has("material"):
		_give_goods(d, str(n["material"]), int(n["n"]))
		_touch(d, p, "met", _n("bond", "need"))
		GameTownMemory.note(d, id, "gave")
		return GameKingdom._ok(d, text("need_met", {"goods": GameKingdom.sentence(goods(str(n["material"]), int(n["n"]))), "town": p["name"], "bond": _num(int(p["bond"]))}))
	var ride := 0.0 if place == id else GameWatch.ride(d, p)
	d._say(text("fighting", {"heir": d.heir.name, "town": p["name"]}))
	if ride > 0.0:
		d.pass_time(ride)
	p = pact(d, id)
	if d.state != "life" or d.battle != null or p.is_empty() or str(p["kind"]) == "broken":
		return GameKingdom._no(GameWatch.text("free_late", {"heir": d.heir.name}))
	if not _fight(d, p, "need"):
		return GameKingdom._no(GameKingdom.text("busy"))
	p["met"] = GameKingdom._year(d)   # (won or not, it has been answered for now)
	return {"ok": true, "message": text("fighting", {"heir": d.heir.name, "town": p["name"]})}


static func _fight(d: GameDynasty, p: Dictionary, why: String) -> bool:
	var foes: Array = []
	for i in _n("fight", "foes"):
		foes.append(GameSaga.era_foe(d))
	return GameWatch._fight(d, p, foes, _f("fight", "level_mult"), why)


# ---------------------------------------------------------------- pacts

## The rival house that keeps a home town from swearing: in a feud with the family and courting that town (read, never written). "" for none.
static func feud_over(d: GameDynasty, id: String) -> String:
	for r in GameRivals.ids():
		if GameFamilyDrama.in_feud(d, str(r)) and GameRivals.chosen_town(d, str(r)) == id:
			return str(r)
	return ""


## The next pact a town could agree: "trade", "ally", or "" for one that has sworn already.
static func next_kind(p: Dictionary) -> String:
	return {"met": "trade", "trade": "ally"}.get(str(p.get("kind", "")), "")


static func agree_error(d: GameDynasty, id: String) -> String:
	var p := pact(d, id)
	var kind := next_kind(p)
	if kind == "":
		return GameKingdom.text("busy")
	var why := deal_error(d, id)
	if why != "":
		return why
	if int(p["bond"]) < _n(kind, "at"):
		return text("bond_short", {"n": _num(_n(kind, "at"))})
	if kind == "ally":
		if GameKingdom._year(d) - int(p["since"]) < _n("ally", "years"):
			return text("years_short", {"n": _num(_n("ally", "years")), "year": _num(int(p["since"]) + _n("ally", "years"))})
		var r := feud_over(d, id)
		if r != "":
			return text("feud", {"rival": GameRivals.surname(d, r), "town": p["name"]})
	return ""


## Agrees the next pact with a town: trade, then an alliance.
static func agree(d: GameDynasty, id: String) -> Dictionary:
	var why := agree_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var p := pact(d, id)
	p["kind"] = next_kind(p)
	p["since"] = GameKingdom._year(d)
	return GameKingdom._ok(d, text("traded" if p["kind"] == "trade" else "allied", {"house": d.dynasty_name, "town": p["name"]}))


## Stops dealing with a town. With a pact it is a broken word, remembered for years; without one nothing was promised.
static func leave(d: GameDynasty, id: String) -> Dictionary:
	var p := pact(d, id)
	if p.is_empty() or str(p["kind"]) == "broken" or deal_error(d, id) != "":
		return GameKingdom._no(deal_error(d, id) if deal_error(d, id) != "" else GameKingdom.text("busy"))
	if not trades(p):
		_forget(d, id)
		return GameKingdom._ok(d, text("left", {"town": p["name"]}))
	_end(p, GameKingdom._year(d))
	_drop_request(d, id)
	GameTownMemory.note(d, id, "broke")
	return GameKingdom._ok(d, text("broke", {"house": d.dynasty_name, "town": p["name"], "n": _num(_n("bond", "broken_years"))}))


static func _end(p: Dictionary, y: int) -> void:
	p.merge(BLANK.merged({"kind": "broken", "since": y, "until": y + _n("bond", "broken_years")}, true), true)


static func _forget(d: GameDynasty, id: String) -> void:
	GameKingdom._put(d, "pacts", pacts(d).filter(func(p): return str(p["id"]) != id))
	_drop_request(d, id)


static func _drop_request(d: GameDynasty, id: String) -> void:
	if str(request(d)["id"]) == id:
		if waiting(d) == id:
			d.pending_event = {}
		_put_request(d, "", "", 0, -1, int(request(d)["last"]))


## A town has become the house's own (GameKingdom.buy): what was agreed with it is at an end, and nothing was broken.
static func on_held(d: GameDynasty, id: String) -> void:
	if not pact(d, id).is_empty():
		_forget(d, id)


# ---------------------------------------------------------------- trade

## The town of the house's a pact helps: the nearest that obeys it, {} for none.
static func helps(d: GameDynasty, p: Dictionary) -> Dictionary:
	var best := {}
	var far := 1 << 62
	for h in GameKingdom.holdings(d):
		if not GameWatch.occupied(h) and _way(p, h) < far:
			far = _way(p, h)
			best = h
	return best


## The pacts that bring a holding trade: at most `per_town`, in the order they were begun.
static func partners(d: GameDynasty, h: Dictionary) -> Array:
	if not d.kingdom.has("pacts") or not laws(d):
		return []
	return pacts(d).filter(func(p): return trades(p) and str(helps(d, p).get("id", "")) == str(h["id"])).slice(0, _n("trade", "per_town"))


## What trade adds to a holding's dues of `gold` a year (GameKingdom.dues).
static func trade_gold(d: GameDynasty, h: Dictionary, gold: int) -> int:
	var n := partners(d, h).size()
	return n * mini(int(round(float(gold) * _f("trade", "share"))), GameKingdom._gold(d, _f("trade", "top"))) if n > 0 else 0


# ---------------------------------------------------------------- riders

## The most riders of a town count for in a defence: by its size and its temper.
static func power(d: GameDynasty, p: Dictionary) -> float:
	return minf(_f("ally", "max"), _f("ally", "city" if GameTownPlan.is_city_home(str(p["arch"])) else "town") + float(data()["tempers"][temper(d, str(p["id"]))]["riders"]))


## The allies whose riders stand with a town now.
static func riders(d: GameDynasty, id: String) -> Array:
	if not d.kingdom.has("pacts") or id == "":
		return []
	return pacts(d).filter(func(p): return str(p["kind"]) == "ally" and str(p["rides"]) == id)


## The year an ally's riders can ride again, -1 when they can now.
static func aid_wait(d: GameDynasty, p: Dictionary) -> int:
	var next := int(p["aid"]) + _n("ally", "every")
	return next if int(p["aid"]) >= 0 and GameKingdom._year(d) < next else -1


## Why an ally's riders cannot be called to the threatened town ("" when they can).
static func send_error(d: GameDynasty, id: String) -> String:
	var p := pact(d, id)
	if waiting(d) != "":
		return text("answer_first", {"town": pact(d, waiting(d))["name"]})
	if p.is_empty() or str(p["kind"]) != "ally" or not laws(d) or GameKingdom._busy(d):
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	var t := GameWatch.threat(d)
	if t.is_empty():
		return text("riders_none")
	if aid_wait(d, p) >= 0:
		return text("aid_wait", {"year": _num(aid_wait(d, p))})
	return text("riders_full") if riders(d, str(t["id"])).size() >= _n("ally", "riders_max") else ""


## Whether an ally's riders would better the odds of the threatened town: a town with no watch is held to a limit (`stand`).
static func betters(d: GameDynasty) -> bool:
	var h := GameKingdom.holding(d, str(GameWatch.threat(d).get("id", "")))
	return not h.is_empty() and (int(GameWatch.of(h)["n"]) > 0 or float(GameWatch.stood(d, h)["share"]) < _f("ally", "bare_max"))


## Calls an ally's riders to the town a host is gathering against: they stay until it is settled.
static func send_for(d: GameDynasty, id: String) -> Dictionary:
	var why := send_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var p := pact(d, id)
	p["rides"] = str(GameWatch.threat(d)["id"])
	p["aid"] = GameKingdom._year(d)
	return GameKingdom._ok(d, text("coming", {"ally": p["name"], "town": GameKingdom.holding(d, str(p["rides"]))["name"]}))


## The host is settled, or never came (GameWatch._put_threat): the riders go home.
static func riders_home(d: GameDynasty) -> void:
	for p in pacts(d):
		p["rides"] = ""


## A town's defence (GameWatch.defence_of's {share, lines}) with its allies' riders beside it: a line of their own, `allies`. A town with no
## watch is brought to `bare_max` at most by them, and the limit rises with the watch, so allies are a help and never the whole of it.
static func stand(d: GameDynasty, h: Dictionary, own: Dictionary) -> Dictionary:
	var through := 1.0
	for p in riders(d, str(h["id"])):
		through *= 1.0 - power(d, p)
	if through >= 1.0:
		return own
	var bare := _f("ally", "bare_max")
	var share := float(own["share"])
	var top := maxf(share, bare + (1.0 - bare) * minf(1.0, float(own["lines"]["guards"]) / float(GameWatch.data()["defence"]["guards_max"])))
	var out := minf(top, 1.0 - (1.0 - share) * maxf(through, 1.0 - _f("ally", "max")))
	return {"share": out, "lines": (own["lines"] as Dictionary).merged({"allies": 1.0 - (1.0 - out) / (1.0 - share) if share < 1.0 else 0.0})}


# ---------------------------------------------------------------- the years

## The kingdom's year `y` (GameKingdom.on_years, after the Watch's). Elders keep things as they are until the heir is grown.
static func on_realm_year(d: GameDynasty, y: int, _first: int, told: Array) -> void:
	if not laws(d) or not (d.kingdom.has("pacts") or d.kingdom.has("request")) or d.heir.age - (d.world.year - float(y)) < float(GameKingdom.ADULT):
		return
	for p in pacts(d).duplicate():
		visits += 1
		if str(p["kind"]) == "broken":
			if y >= int(p["until"]):
				_forget(d, str(p["id"]))
				told.append(text("forgotten", {"town": p["name"]}))
			continue
		if int(p["seen"]) < y - 1:
			_shift(p, -_n("bond", "fade"))
			if not trades(p):   # (nothing was promised: it never sinks under where it would begin)
				p["bond"] = maxi(int(p["bond"]), int(profile(d, str(p["id"]), y)["start"]))
		_faded(d, p, y, told)
	_asked(d, y, told)


## A pact whose bond has worn out is over. Whether it is.
static func _faded(d: GameDynasty, p: Dictionary, y: int, told: Array) -> bool:
	if not trades(p) or int(p["bond"]) >= _n("bond", "end"):
		return false
	_end(p, y)
	_drop_request(d, str(p["id"]))
	told.append(text("faded", {"town": p["name"], "house": d.dynasty_name}))
	return true


## A new heir (GameKingdom.on_succession): every bond is a little weaker.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	if not d.kingdom.has("pacts") or not laws(d):
		return
	var by := _n("bond", "succession")
	var told: Array = []
	if pacts(d).all(func(p): return str(p["kind"]) == "broken"):
		return
	for p in pacts(d):
		if str(p["kind"]) == "broken":
			continue
		var floor_at := 0 if trades(p) else mini(int(p["bond"]), int(profile(d, str(p["id"]))["start"]))
		p["bond"] = maxi(floor_at, int(p["bond"]) + by)
		_faded(d, p, GameKingdom._year(d), told)
	msgs.append(text("heir_new", {"heir": c.name, "bond": _num(by)}))
	msgs.append_array(told)


## A town leaves the house (GameKingdom._leave). With the last of them the house has nothing to offer: its pacts are broken.
static func on_leave(d: GameDynasty, id: String) -> void:
	for p in pacts(d):
		if str(p["rides"]) == id:
			p["rides"] = ""
	if GameKingdom.holdings(d).is_empty():
		for p in pacts(d).duplicate():
			if trades(p):
				_end(p, GameKingdom._year(d))
			elif str(p["kind"]) != "broken":
				_forget(d, str(p["id"]))
		if str(request(d)["id"]) != "":
			_drop_request(d, str(request(d)["id"]))
		if pacts(d).is_empty():
			GameKingdom._put(d, "request", {})


# ---------------------------------------------------------------- what an ally asks

## The ally whose envoy waits for an answer now, "" for none.
static func waiting(d: GameDynasty) -> String:
	if d.pending_event.is_empty() or str(d.pending_event.get("stage", "")) == "result" or not d.kingdom.has("request") or str(d.pending_event.get("id", "")) != str(request(d)["event"]):
		return ""
	return str(request(d)["id"])


## Whether the waiting event is one of these with nothing behind it (a damaged save): GameEvents lets it go.
static func stale(d: GameDynasty) -> bool:
	return data()["requests"].has(str(d.pending_event.get("id", ""))) and str(d.pending_event.get("stage", "")) != "result" and waiting(d) == ""


## Whether an envoy may come in the year `y`: nothing else waits, and no host has come this year. One kingdom event a year.
static func _may_ask(d: GameDynasty, y: int) -> bool:
	return not d.has_pending_event() and not d.kingdom.has("fight") and GameWatch.last(d) != y and GameMartial.siege(d).is_empty()


static func _asked(d: GameDynasty, y: int, told: Array) -> void:
	var q := request(d)
	if str(q["id"]) != "":
		var p := pact(d, str(q["id"]))
		if waiting(d) != "":
			if y >= int(q["year"]) + _n("asks", "wait") and not d.pending_event.has("riding"):   # nobody answered for a year
				told.append(_settle(d, p, "unanswered", _n("asks", "unanswered"))["t"])
		elif _may_ask(d, y):   # (the heir who should have answered is gone: the envoy asks the next one)
			_put_request(d, str(q["id"]), str(q["event"]), int(q["n"]), y, y)
			_come(d, p, told)
		return
	if not _may_ask(d, y) or (int(q["last"]) >= 0 and y - int(q["last"]) < _n("asks", "rest")):
		return
	var pick := {}
	var best := _f("asks", "yearly")
	for p in pacts(d):
		if str(p["kind"]) != "ally" or y - int(p["since"]) < _n("asks", "grace"):
			continue
		var x := _dice([d.seed_value, "league_ask", p["id"], y]).randf()
		if x < best:
			best = x
			pick = p
	if pick.is_empty():
		return
	var r := _dice([d.seed_value, "league_what", pick["id"], y])
	var event := _pick(data()["tempers"][temper(d, str(pick["id"]))]["asks"], r)
	var n := 0
	match str(data()["requests"][event]):
		"gold":
			n = r.randi_range(int(data()["asks"]["gold"][0]), int(data()["asks"]["gold"][1])) / 10 * 10
		"grain":
			n = r.randi_range(int(data()["asks"]["grain"][0]), int(data()["asks"]["grain"][1]))
	_put_request(d, str(pick["id"]), event, n, y, y)
	_come(d, pick, told)


static func _come(d: GameDynasty, p: Dictionary, told: Array) -> void:
	if not GameEvents.begin(d, str(request(d)["event"]), "kingdom"):
		return
	if str(p["id"]) in GameTown.towns() and not GameFarTravel.is_far_town(str(p["id"])):
		d.pending_event["place"] = p["id"]
	d.pending_event["town"] = p["name"]
	told.append(text("come", {"town": p["name"], "ask": ask_words(d)}))


## What is asked, in words ("180 gold").
static func ask_words(d: GameDynasty) -> String:
	var q := request(d)
	match str(data()["requests"].get(str(q["event"]), "")):
		"gold":
			return text("ask_gold", {"gold": _num(ask_gold(d))})
		"grain":
			return text("ask_grain", {"n": _num(int(q["n"]))})
	return text("ask_fight")


## The gold that answers it: what is asked, what the grain would cost, or hired swords.
static func ask_gold(d: GameDynasty) -> int:
	var q := request(d)
	match str(data()["requests"].get(str(q["event"]), "")):
		"gold":
			return GameKingdom._gold(d, float(q["n"]))
		"grain":
			return GameKingdom._gold(d, float(q["n"]) * _f("asks", "grain_gold"))
	return GameKingdom._gold(d, _f("asks", "swords"))


## How the house stands with the town of the waiting event, for the event's own page ("" for any other event).
static func event_line(d: GameDynasty) -> String:
	var p := pact(d, waiting(d))
	return "" if p.is_empty() else text("event_line", {"town": p["name"], "n": _num(int(p["bond"])), "helped": _num(_n("asks", "helped")), "refused": _num(-_n("asks", "refused"))})


static func choice_error(d: GameDynasty, how: String) -> String:
	if waiting(d) == "":
		return GameKingdom.text("busy")
	match how:
		"gold":
			return _can_pay(d, ask_gold(d))
		"goods":
			return _goods_error(d, str(data()["grain"]), int(request(d)["n"]))
	return ""


## What a choice of the event says after its words.
static func choice_note(d: GameDynasty, how: String) -> String:
	var p := pact(d, waiting(d))
	if p.is_empty():
		return ""
	match how:
		"gold":
			return text("note_gold", {"gold": _num(ask_gold(d))})
		"goods":
			return text("note_goods", {"n": _num(int(request(d)["n"])), "have": _num(GameCraft.have(d, str(data()["grain"])))})
		"ride":
			return text("note_fight") if GameWatch.ride(d, p) <= 0.0 else text("note_ride", {"time": GameWatch.ride_words(d, p)})
	return text("note_refuse", {"bond": _num(_n("asks", "refused"))})


## The event's answer (`aid_ally` in an outcome), settled here but for a ride, whose fight begins once its time has passed (`begin_fight`).
static func answer(d: GameDynasty, how: String) -> Array:
	var p := pact(d, waiting(d))
	if p.is_empty() or how == "ride" or choice_error(d, how) != "":
		return []
	match how:
		"gold":
			d.heir.gold -= ask_gold(d)
		"goods":
			_give_goods(d, str(data()["grain"]), int(request(d)["n"]))
		"refuse":
			return [_settle(d, p, "refused", _n("asks", "refused"))]
	return [_settle(d, p, "helped", _n("asks", "helped"))]


## The request is over, and how: the bond moves, and the envoy goes home.
static func _settle(d: GameDynasty, p: Dictionary, how: String, by: int) -> Dictionary:
	var open := waiting(d) != "" and how == "unanswered"
	_put_request(d, "", "", 0, -1, int(request(d)["last"]))
	if open:
		d.pending_event = {}
	_touch(d, p, "", by)
	GameTownMemory.note(d, str(p["id"]), str(GameTownMemory.LEAGUE.get(how, "")))
	return {"t": text(how, {"town": p["name"], "heir": d.heir.name, "bond": _num(int(p["bond"]))}), "k": "good" if by > 0 else "bad"}


## The heir has come to the ally that called (GameEvents, after the ride): the foes' names, [] when no fight began.
static func begin_fight(d: GameDynasty) -> Array:
	var p := pact(d, str(request(d)["id"]))
	if p.is_empty() or d.state != "life" or d.battle != null or not _fight(d, p, "ask"):
		return []
	d.battle_kind = "event"
	return d.battle.enemies.map(func(e): return e["name"])


## A fight for a town the house deals with is over (GameKingdom.after_fight, which has let the note of it go).
static func after_fight(d: GameDynasty, f: Dictionary, result: String, msgs: Array) -> void:
	var p := pact(d, str(f["id"]))
	if p.is_empty() or str(p["kind"]) == "broken":
		return
	var line := ""
	if str(f["for"]) == "need":
		_touch(d, p, "met", _n("bond", "need") if result == "victory" else 0)
		line = text("fought" if result == "victory" else "fought_not", {"heir": d.heir.name, "town": p["name"], "bond": _num(int(p["bond"]))})
	elif str(request(d)["id"]) == str(f["id"]):
		var how := "ask_won" if result == "victory" else ("ask_fled" if result == "fled" else "ask_lost")
		line = str(_settle(d, p, how, {"ask_won": _n("asks", "helped"), "ask_fled": _n("asks", "fled"), "ask_lost": 0}[how])["t"])
	if line != "":
		msgs.append(line)
		d._say(line)
	if str(f["for"]) == "need" and result in ["victory", "fled"]:
		GameTownMemory.tell(d, msgs, str(f["id"]), "fought" if result == "victory" else "ran")


# ---------------------------------------------------------------- what is said and seen of it

## What a person of a town the house deals with adds when the heir talks to them, a hash `h` choosing (GameTalk): "" anywhere else.
static func say(d: GameDynasty, who: Dictionary, h: int) -> String:
	if not d.kingdom.has("pacts") or not laws(d) or h % 100 >= int(data()["say_percent"]):
		return ""
	var p := pact(d, str(who.get("place", "")))
	var key := {"trade": "greet_trade", "ally": "greet_ally", "broken": "greet_broken"}.get(str(p.get("kind", "")), "") as String
	if key == "":
		return ""
	var lines: Array = data()[key]
	var own := helps(d, p)
	return str(lines[(h / 100) % lines.size()]).format({"heir": d.heir.name, "house": d.dynasty_name, "town": own.get("name", d.dynasty_name)})


## The line the world map's card adds for a town the house deals with, "" for none.
static func map_note(d: GameDynasty, id: String) -> String:
	var p := pact(d, id) if d.kingdom.has("pacts") else {}
	return "" if p.is_empty() else text("map_" + str(p["kind"]), {"bond": _num(int(p["bond"])), "year": _num(int(p["until"]))})


## The colour a town's riders and envoys wear.
static func color(d: GameDynasty, id: String) -> String:
	return str(data()["tempers"][temper(d, id)]["color"])


# ---------------------------------------------------------------- loading

## The saved pacts (GameKingdom.load_state): towns of this world, each once, none the house holds or has raised.
static func load_pacts(v: Variant, held: Array) -> Array:
	var out: Array = []
	var seen := {}
	for h in held:
		seen[h["id"]] = true
	for e in GameLoad.dicts(v):
		if out.size() >= _n("limits", "pacts") or GameSettle.is_own(GameLoad.text(e.get("id"))):
			continue
		var p := GameKingdom._load_place(e, seen, true)
		if p.is_empty():
			continue
		seen[p["id"]] = true
		var kind := GameLoad.text(e.get("kind"))
		if kind not in KINDS:
			kind = "met"
		if held.is_empty() and kind != "broken":   # (a house with no town has only broken words)
			continue
		p.merge(BLANK)
		p["kind"] = kind
		p["since"] = GameLoad.whole(e.get("since"), 0, 0)
		if kind == "broken":
			p["until"] = GameLoad.whole(e.get("until"), 0, 0)
		else:
			p["bond"] = GameLoad.whole(e.get("bond"), 0, 0, 100)
			for k in ["seen", "sent", "called", "met", "aid"]:
				p[k] = GameLoad.whole(e.get(k), -1, -1)
			if kind == "ally" and held.any(func(h): return h["id"] == GameLoad.text(e.get("rides"))):
				p["rides"] = str(e["rides"])
		out.append(p)
	return out


## The saved request, of an ally among `list`, or only the year of the last. {} for none.
static func load_request(v: Variant, list: Array) -> Dictionary:
	var q := GameLoad.dict(v)
	var last := GameLoad.whole(q.get("last"), -1, -1)
	var id := GameLoad.text(q.get("id"))
	var event := GameLoad.text(q.get("event"))
	if q.is_empty():
		return {}
	if not data()["requests"].has(event) or not list.any(func(p): return p["id"] == id and p["kind"] == "ally"):
		return {} if last < 0 else NO_REQUEST.merged({"last": last}, true)
	var a: Dictionary = data()["asks"]
	var kind := str(data()["requests"][event])
	var n := 0 if kind == "fight" else GameLoad.whole(q.get("n"), int(a[kind][0]), int(a[kind][0]), int(a[kind][1]))
	return {"id": id, "event": event, "n": n, "year": GameLoad.whole(q.get("year"), 0, 0), "last": maxi(0, last)}


## The saved fight for a town of `list`, {} when it is none of these.
static func load_fight(v: Dictionary, list: Array) -> Dictionary:
	var why := GameLoad.text(v.get("for"))
	var id := GameLoad.text(v.get("id"))
	return {"id": id, "for": why} if why in FIGHTS and list.any(func(p): return p["id"] == id and p["kind"] != "broken") else {}


## Years a damaged save puts in the future are brought back to `now` (GameWatch.mend_years), and riders stand only where a host is told of.
static func mend_years(d: GameDynasty, now: int) -> void:
	var at := str(GameWatch.threat(d).get("id", ""))
	for p in pacts(d):
		for k in ["since", "seen", "sent", "called", "met", "aid"]:
			p[k] = mini(int(p[k]), now)
		p["until"] = mini(int(p["until"]), now + _n("bond", "broken_years"))
		if str(p["rides"]) != at:
			p["rides"] = ""
	if d.kingdom.has("request"):
		for k in ["year", "last"]:
			d.kingdom["request"][k] = mini(int(d.kingdom["request"][k]), now)


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	for k in ["limits", "tempers", "ruler_years", "bond", "trade", "ally", "asks", "grain", "needs", "fight", "requests", "say_percent", "text", "words", "greet_trade", "greet_ally", "greet_broken"]:
		if not d.has(k):
			bad.append("league.json has no %s" % k)
	if not bad.is_empty():
		return bad
	var b: Dictionary = d["bond"]
	var t: Dictionary = d["trade"]
	var a: Dictionary = d["ally"]
	var q: Dictionary = d["asks"]
	if int(d["limits"]["pacts"]) < 1 or int(d["limits"]["pacts"]) > 12 or int(d["limits"]["shown"]) < 1 or int(d["ruler_years"]) < 1:
		bad.append("league.json: limits.pacts is 1 to 12, shown and ruler_years 1 or more")
	for k in ["envoy_gold", "envoy", "call_gold", "call", "need", "need_years", "fade"]:
		if int(b[k]) < 1:
			bad.append("league.json: bond.%s must be 1 or more" % k)
	if not bad.is_empty():
		return bad
	if int(b["succession"]) > 0 or int(b["broken_years"]) < 1 or not (int(b["end"]) < int(t["at"]) and int(t["at"]) < int(a["at"]) and int(a["at"]) <= 100):
		bad.append("league.json: bond.end, trade.at and ally.at must rise in that order, a new heir must weaken a bond and a broken word must wait")
	# what a pact brings a year is less than its bond costs: `by` points last `by` / fade years and the year they are given
	for w in [["envoy", float(b["envoy_gold"]), int(b["envoy"])], ["call", float(b["call_gold"]), int(b["call"])]]:
		if float(t["top"]) * (float(w[2]) / float(b["fade"]) + 1.0) > float(w[1]):
			bad.append("league.json: trade.top must stay under what a bond kept by the %s costs a year" % w[0])
	if float(t["share"]) <= 0.0 or float(t["share"]) > 0.2 or float(t["top"]) <= 0.0 or int(t["per_town"]) < 1:
		bad.append("league.json: trade needs a share up to 0.2, a top above 0 and per_town 1 or more")
	if float(a["town"]) <= 0.0 or float(a["city"]) < float(a["town"]) or float(a["max"]) > 0.5 or float(a["bare_max"]) > 0.5 or float(a["max"]) < float(a["city"]) or int(a["every"]) < 1 or int(a["riders_max"]) < 1 or int(a["years"]) < 1 or int(a["figures"]) < 1 or int(a["figures"]) > 4:
		bad.append("league.json: ally needs riders above 0, a city's no fewer, max and bare_max at most 0.5, and years, every and riders_max of 1 or more")
	if float(q["yearly"]) <= 0.0 or float(q["yearly"]) > 0.5 or int(q["rest"]) < 1 or int(q["wait"]) < 1 or int(q["helped"]) < 1 or int(q["refused"]) >= 0 or int(q["unanswered"]) > int(q["refused"]) or int(q["fled"]) >= 0:
		bad.append("league.json: asks needs a yearly chance up to 0.5, rest and wait of 1 or more, and refusing, fleeing and silence must cost")
	for k in ["gold", "grain"]:
		if int(q[k][0]) < 1 or int(q[k][1]) < int(q[k][0]):
			bad.append("league.json: asks.%s must be a range above 0" % k)
	# a need or a request met with goods is worth what so many points of bond could bring
	var worth := func(material: String, n: int) -> float: return GameShops.unit_price(material) * float(n)
	if not GameMaterials.has(str(d["grain"])) or worth.call(str(d["grain"]), int(q["grain"][0])) < float(t["top"]) * float(int(q["helped"])):
		bad.append("league.json: grain must be a material, and what is asked of it worth more than the bond it brings")
	if float(q["gold"][0]) < float(t["top"]) * float(int(q["helped"]) + 1) or float(q["swords"]) < float(t["top"]) * float(int(q["helped"]) + 1) or float(q["grain_gold"]) * float(q["grain"][0]) < float(t["top"]) * float(int(q["helped"]) + 1):
		bad.append("league.json: helping an ally with gold must cost more than the bond could bring")
	for id in d["needs"]:
		var n: Dictionary = d["needs"][id]
		if str(n.get("text", "")) == "":
			bad.append("league.json: the need '%s' has no text" % id)
		if n.has("material"):
			if not GameMaterials.has(str(n["material"])) or int(n.get("n", 0)) < 1 or worth.call(str(n["material"]), int(n["n"])) < float(t["top"]) * float(int(b["need"]) + 1):
				bad.append("league.json: the need '%s' must be a material, worth more than the bond it brings" % id)
		elif int(n.get("foes", 0)) < 1:
			bad.append("league.json: the need '%s' needs a material or foes" % id)
	if int(d["fight"]["foes"]) < 1 or int(d["fight"]["foes"]) > 4 or float(d["fight"]["level_mult"]) <= 0.0:
		bad.append("league.json: fight needs 1 to 4 foes and a level_mult above 0")
	for id in d["tempers"]:
		var m: Dictionary = d["tempers"][id]
		if int(m["start"]) < 1 or int(m["start"]) >= int(t["at"]) or float(m["riders"]) < 0.0 or str(m["title"]) == "" or not Color.html_is_valid(str(m["color"])):
			bad.append("league.json: the temper '%s' needs a start under trade.at, a title, a colour and riders of 0 or more" % id)
		for k in m["needs"]:
			if not d["needs"].has(k) or float(m["needs"][k]) <= 0.0:
				bad.append("league.json: the temper '%s' names the unknown need '%s'" % [id, k])
		for k in m["asks"]:
			if not d["requests"].has(k) or float(m["asks"][k]) <= 0.0:
				bad.append("league.json: the temper '%s' names the unknown request '%s'" % [id, k])
		if (d["words"].get(id, []) as Array).is_empty():
			bad.append("league.json: words needs a line for '%s'" % id)
	for id in d["requests"]:
		var ev := GameEvents.event_def(str(id))
		if str(d["requests"][id]) not in ["gold", "grain", "fight"] or ev.is_empty() or not bool(ev.get("kingdom", false)):
			bad.append("league.json: the request '%s' must be gold, grain or fight, and an event marked kingdom" % id)
			continue
		var hows: Array = ev["choices"].map(func(c): return str(GameEvents.outcome_for(c, "always").get("aid_ally", "")))
		if hows.back() != "refuse" or "gold" not in hows or hows[0] == "ride":
			bad.append("events.json: '%s' must be answerable from home with gold, first with something other than a ride, and refused last" % id)
	return bad
