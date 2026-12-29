## The kingdom, stage 6: the Crown (data/world/crown.json; the section ui/play/kingdom_crown.gd of the Kingdom panel). A house with towns
## enough, an ally and a great deed raises a crown: the realm gets a name, a capital and one law, grown relatives govern its towns, and old
## allies may swear to it. When an heir dies the realm is tested: some governors kneel, one may hold their town back.
## STATE: `kingdom.crown`, in the order of BLANK, what is blank left out: `name` ("" with no crown), `capital` (a town held), `law`, `since`
## (the year), `law_gen` (the generation that set the law), `few` (the years with too few towns), `governors` [{town, id (a child of the heir's,
## 0 for a brother, sister or elder), name, gen}], `sworn` [ids of allies], `near` [{id, n}] (years an ally has stood by the crown), `young`
## [{name, year}] (brothers and sisters not grown yet, and when they will be), `back` {town, name, since, tried} (the town held back), `led`
## (hosts beaten with an heir at the head, 0 or 1) and `raised` (the generation of the first crown: its reward came then and never comes again).
## THE RULES ARE THOSE OF `kingdom_gen` LAWS (4); a house on fewer has none of it until it adopts them. No die is drawn here at all: who would
## hold a town back is worked out from what GameKin and GameGrudges would make of each child (`trial`), so the choosing screen tells it
## before the heir is chosen, and `before_heir` does exactly what was told.
## WHAT CAN BE LOST: one town a succession, never the capital, never the last, never one a host holds or is marching on, and only after
## `trial.years` years a grown heir let pass: the years of one who is not grown yet do not count.
## MONEY: raising costs `raise.gold` each time and its glory comes once. What sworn towns pay goes into the capital's dues, before the
## house's share, so it reaches the purse as every town's gold does: by half at most.
class_name GameCrown
extends RefCounted

const PATH := "res://data/world/crown.json"
const LAWS := 4
const FIGHTS := ["back"]   # what a fight of the kingdom's may be for here (`kingdom.fight.for`)
const BLANK := {"name": "", "capital": "", "law": "", "since": -1, "law_gen": 0, "few": 0, "governors": [], "sworn": [], "near": [], "young": [], "back": {}, "led": 0, "raised": 0}
const KEPT := ["led", "raised", "back"]   # what stays when the crown is laid aside

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _n(part: String, key: String) -> int:
	return int(data()[part][key])


static func _num(n: int) -> String:
	return GameText.num(n)


static func laws(d: GameDynasty) -> bool:
	return d.kingdom_gen >= LAWS


# ---------------------------------------------------------------- the state

static func _of(d: GameDynasty, key: String) -> Variant:
	return (d.kingdom.get("crown", BLANK) as Dictionary).get(key, BLANK[key])


static func _write(d: GameDynasty, to: Dictionary) -> void:
	var was: Dictionary = d.kingdom.get("crown", {})
	var out := {}
	for k in BLANK:
		var v: Variant = to.get(k, was.get(k, BLANK[k]))
		if v != BLANK[k]:
			out[k] = v
	GameKingdom._put(d, "crown", out)


static func crowned(d: GameDynasty) -> bool:
	return str(_of(d, "name")) != ""


## The generation that raised the house's first crown, 0 for none.
static func first_raised(d: GameDynasty) -> int:
	return int(_of(d, "raised"))


static func name_of(d: GameDynasty) -> String:
	return str(_of(d, "name"))


static func capital(d: GameDynasty) -> String:
	return str(_of(d, "capital"))


static func law_def(id: String) -> Dictionary:
	for l in data()["laws"]:
		if str(l["id"]) == id:
			return l
	return {}


## The law in force, {} with no crown.
static func law(d: GameDynasty) -> Dictionary:
	return law_def(str(_of(d, "law"))) if crowned(d) else {}


static func law_about(id: String) -> String:
	var l := law_def(id)
	return str(l["about"]).format({"settlers": _num(int(l.get("settlers", 0))), "dues": _pct(1.0 - float(l.get("dues", 1.0))), "wages": _pct(1.0 - float(l.get("wages", 1.0))),
		"rest": _num(GameKingdom._n("order", "rest") + int(l.get("rest", 0))), "share": _num(int(l.get("share", 100)))})


static func _pct(f: float) -> String:
	return _num(roundi(f * 100.0))


static func town_name(d: GameDynasty, id: String) -> String:
	var h := GameKingdom.holding(d, id)
	return str(h["name"]) if not h.is_empty() else str(GameLeague.pact(d, id).get("name", id))


## What the head of a crowned house is called, "" with no crown.
static func title(d: GameDynasty) -> String:
	return text("queen" if d.heir.sex == GameSex.FEMALE else "king") if crowned(d) else ""


# ---------------------------------------------------------------- what the law does (GameKingdom, GameSettle, GameWatch and GameWorks ask)

## Added to the chance in a hundred that settlers come to a settlement.
static func settlers(d: GameDynasty) -> int:
	return int(law(d).get("settlers", 0))


## What every town's own dues are multiplied by.
static func dues_mult(d: GameDynasty) -> float:
	return float(law(d).get("dues", 1.0))


## What a watch's wages are multiplied by.
static func wage_mult(d: GameDynasty) -> float:
	return float(law(d).get("wages", 1.0))


## Added to the order a town drifts toward.
static func rest(d: GameDynasty) -> int:
	return int(law(d).get("rest", 0))


## The most, in a hundred, that the house takes of what a town has left over.
static func share_top(d: GameDynasty) -> int:
	return int(law(d).get("share", 100))


## How many years a work that takes `years` takes under the law (GameWorks): Strong Walls add a fifth, whole years counted up. A shop is no work.
static func works_years(d: GameDynasty, years: int) -> int:
	return years + ceili(float(years * int(law(d).get("works", 0))) / 100.0)


## The house's share, in a hundred, of what is left over in a holding: what was set, as far as the law allows; nothing from a town held back.
static func share_of(d: GameDynasty, h: Dictionary) -> int:
	return 0 if is_back(d, str(h["id"])) else mini(int(h["share"]), share_top(d))


## What the towns sworn to the crown pay in a year into what the capital takes in.
static func tribute(d: GameDynasty, h: Dictionary) -> int:
	if not crowned(d) or str(h["id"]) != capital(d) or GameWatch.occupied(h):
		return 0
	return sworn(d).size() * oath_gold(d)


static func oath_gold(d: GameDynasty) -> int:
	return GameKingdom._gold(d, float(data()["fealty"]["gold"]))


# ---------------------------------------------------------------- raising it

## The great deed a crown needs: a ruin raised and lived in, a goal to rule a town finished, or a host beaten with the heir at the head.
static func deed(d: GameDynasty) -> bool:
	return int(_of(d, "led")) > 0 or GameKingdom.holdings(d).any(func(h): return h.has("site") and int(h["homes"]) > 0) \
		or GameHouseGoals.done(d).keys().any(func(g): return str(g).begins_with("rule_"))


static func gold(d: GameDynasty) -> int:
	return GameKingdom._gold(d, float(data()["raise"]["gold"]))


## The towns that could be a capital, held long enough to be calm: those that obey the house.
static func capitals(d: GameDynasty) -> Array:
	return GameKingdom.holdings(d).filter(func(h): return GameKingdom.rules(d, str(h["id"])))


## What a crown asks for, as [{what, ok}] with the words for each.
static func needs(d: GameDynasty) -> Array:
	var r: Dictionary = data()["raise"]
	var calm := capitals(d).filter(func(h): return int(h["order"]) >= int(r["order"])).size()
	var allies := GameLeague.pacts(d).filter(func(p): return str(p["kind"]) == "ally").size()
	return [{"what": text("need_towns", {"n": _num(calm), "max": _num(int(r["towns"])), "order": _num(int(r["order"]))}), "ok": calm >= int(r["towns"])},
		{"what": text("need_ally", {"n": _num(allies), "max": _num(int(r["allies"]))}), "ok": allies >= int(r["allies"])},
		{"what": text("need_deed"), "ok": deed(d)},
		{"what": text("need_gold", {"gold": _num(gold(d))}), "ok": d.heir.gold >= gold(d)}]


## Why no crown can be raised now, "" when one can.
static func raise_error(d: GameDynasty) -> String:
	if not laws(d) or GameKingdom._busy(d) or crowned(d):
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	if not needs(d).slice(0, 3).all(func(n): return n["ok"]):
		return text("raise_short")
	return "" if d.heir.gold >= gold(d) else text("gold_short", {"gold": _num(gold(d))})


static func default_name(d: GameDynasty) -> String:
	return GameSettle.clean_name(text("name", {"house": d.dynasty_name}))


## Raises the crown of a realm called `realm`, its capital at `at`, under the law `law_id`. The glory of it comes the first time only.
static func raise(d: GameDynasty, realm: String, at: String, law_id: String) -> Dictionary:
	var why := raise_error(d)
	if why == "" and GameSettle.clean_name(realm) == "":
		why = text("name_short")
	if why == "" and (law_def(law_id).is_empty() or not GameKingdom.rules(d, at) or is_back(d, at)):
		why = GameKingdom.text("busy")
	if why != "":
		return GameKingdom._no(why)
	d.heir.gold -= gold(d)
	var first := int(_of(d, "raised")) == 0
	_write(d, {"name": GameSettle.clean_name(realm), "capital": at, "law": law_id, "since": GameKingdom._year(d), "law_gen": d.gen, "raised": d.gen if first else int(_of(d, "raised"))})
	var vals := {"heir": d.heir.name, "name": name_of(d), "capital": town_name(d, at), "house": d.dynasty_name}
	var out := GameKingdom._ok(d, text("raised", vals))
	if first:
		d._add_echo("glory", "crown", text("raised_echo", vals), float(data()["raise"]["echo"]))
	else:
		d._say(text("raised_again"))
	return out


static func law_error(d: GameDynasty, id: String) -> String:
	if not crowned(d) or law_def(id).is_empty() or GameKingdom._busy(d):
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	if str(_of(d, "law")) == id:
		return text("law_same")
	return text("law_wait") if int(_of(d, "law_gen")) >= d.gen else ""


static func set_law(d: GameDynasty, id: String) -> Dictionary:
	var why := law_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	_write(d, {"law": id, "law_gen": d.gen})
	return GameKingdom._ok(d, text("law_told", {"heir": d.heir.name, "name": name_of(d), "law": law_def(id)["name"]}))


static func lay_error(d: GameDynasty) -> String:
	if not crowned(d) or GameKingdom._busy(d):
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	return text("lay_back", {"town": town_name(d, str(back(d)["town"]))}) if not back(d).is_empty() else ""


## The house lays its crown aside: nothing comes back, and nothing but the crown goes.
static func lay_down(d: GameDynasty) -> Dictionary:
	var why := lay_error(d)
	if why != "":
		return GameKingdom._no(why)
	var line := text("laid", {"house": d.dynasty_name, "name": name_of(d)})
	_lay(d)
	return GameKingdom._ok(d, line)


static func _lay(d: GameDynasty) -> void:
	var to := {}
	for k in BLANK:
		if k not in KEPT:
			to[k] = BLANK[k]
	_write(d, to)


# ---------------------------------------------------------------- the governors

## The grown relatives who could govern now: [{key, id, name, gen, kin}]. The heir's children at home (GameFamilyDrama counts their years: one
## whose birth is not known is a child), then those of the family who stand by the house (GameKin).
static func relatives(d: GameDynasty) -> Array:
	var out: Array = []
	if d.heir == null:
		return out
	for c in GameFamilyDrama.at_home(d):
		if GameFamilyDrama.is_grown(d, c):
			out.append({"id": c.id, "name": c.full_name(), "gen": 0, "kin": "kin_daughter" if c.sex == GameSex.FEMALE else ("kin_son" if c.sex == GameSex.MALE else "kin_child")})
	for k in d.bloodline.get("kin", []):
		if str(k["role"]) == "wanderer" or not _kin_grown(d, k) or out.any(func(r): return r["id"] == 0 and r["name"] == k["name"] and r["gen"] == int(k["gen"])):
			continue
		out.append({"id": 0, "name": str(k["name"]), "gen": int(k["gen"]), "kin": "kin_near" if int(k["gen"]) >= d.gen else "kin_far"})
	for r in out:
		r["key"] = _key(r)
	return out


static func _key(g: Dictionary) -> String:
	return "%d:%d:%s" % [int(g["id"]), int(g["gen"]), g["name"] if int(g["id"]) == 0 else ""]


## Whether one of GameKin's is grown: the elders are; so is a brother or sister who has governed already, or who is as old as a grown heir (as the
## game counts a new heir's years), unless the crown knew them for a child when the last one died.
static func _kin_grown(d: GameDynasty, k: Dictionary) -> bool:
	var y := GameKingdom._year(d)
	if (_of(d, "young") as Array).any(func(c): return c["name"] == str(k["name"]) and y < int(c["year"])):
		return false
	return int(k["gen"]) < d.gen or d.heir.age >= float(GameKingdom.ADULT) or governors(d).any(func(g): return int(g["id"]) == 0 and g["name"] == str(k["name"]) and int(g["gen"]) == int(k["gen"]))


static func governors(d: GameDynasty) -> Array:
	return _of(d, "governors")


## Who governs a town now, {} for nobody: a relative who has died, wed away or left does so no longer, even before the year says it.
static func governor(d: GameDynasty, town: String) -> Dictionary:
	for g in governors(d):
		if str(g["town"]) == town:
			return g if relatives(d).any(func(r): return r["key"] == _key(g)) else {}
	return {}


## Whether a relative looks after a holding, so that the heir need not (GameKingdom.watched). One who holds it back looks after it too.
static func governed(d: GameDynasty, id: String) -> bool:
	return d.kingdom.has("crown") and (is_back(d, id) or (crowned(d) and not governor(d, id).is_empty()))


## The relatives with no town of their own.
static func free_relatives(d: GameDynasty) -> Array:
	var busy := governors(d).map(_key)
	return relatives(d).filter(func(r): return r["key"] not in busy)


static func governor_error(d: GameDynasty, id: String) -> String:
	if not crowned(d) or GameKingdom._busy(d) or not GameKingdom.holds(d, id):
		return GameKingdom.text("busy")
	return GameKingdom.shut_error(d, GameKingdom.holding(d, id))


## Gives a town to the relative with this key, "" to call whoever governs it home.
static func appoint(d: GameDynasty, id: String, key: String) -> Dictionary:
	var why := governor_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var town: String = GameKingdom.holding(d, id)["name"]
	var left := governors(d).filter(func(g): return str(g["town"]) != id)
	if key == "":
		var was := governor(d, id)
		_write(d, {"governors": left})
		return GameKingdom._ok(d, text("governor_home", {"name": was["name"], "town": town})) if not was.is_empty() else GameKingdom._no(GameKingdom.text("busy"))
	for r in free_relatives(d):
		if r["key"] == key:
			_write(d, {"governors": left + [{"town": id, "id": r["id"], "name": r["name"], "gen": r["gen"]}]})
			return GameKingdom._ok(d, text("governor_set", {"name": r["name"], "town": town}))
	return GameKingdom._no(GameKingdom.text("busy"))


## Governors who are gone from the family, or whose town is, leave the post.
static func _tidy(d: GameDynasty, told: Array) -> void:
	if governors(d).is_empty():
		return
	var keep: Array = []
	var family := relatives(d).map(func(r): return r["key"])
	for g in governors(d):
		if not GameKingdom.holds(d, str(g["town"])):
			continue
		if _key(g) in family:
			keep.append(g)
		else:
			told.append(text("governor_gone", {"name": g["name"], "town": town_name(d, str(g["town"])), "heir": d.heir.name}))
	if keep.size() != governors(d).size():
		_write(d, {"governors": keep})


# ---------------------------------------------------------------- fealty

## The towns sworn to the crown: allies still.
static func sworn(d: GameDynasty) -> Array:
	return (_of(d, "sworn") as Array).filter(func(id): return str(GameLeague.pact(d, str(id)).get("kind", "")) == "ally")


## How many years an ally has stood by the crown at the bond an oath needs.
static func near(d: GameDynasty, id: String) -> int:
	for e in _of(d, "near"):
		if str(e["id"]) == id:
			return int(e["n"])
	return 0


## Why an ally cannot swear now, "" when it can.
static func swear_error(d: GameDynasty, id: String) -> String:
	if not crowned(d) or GameKingdom._busy(d) or id in sworn(d) or str(GameLeague.pact(d, id).get("kind", "")) != "ally":
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	if near(d, id) < _n("fealty", "years"):
		return text("swear_not_yet", {"town": town_name(d, id)})
	if not rank_met(d, id):
		return rank_words(d, id)
	return text("sworn_full", {"n": _num(sworn(d).size())}) if sworn(d).size() >= _n("fealty", "max") else ""


static func rank_met(d: GameDynasty, id: String) -> bool:
	var ranks: Dictionary = data()["fealty"]["ranks"]
	return not ranks.has(id) or GameFactions.at_least(d, GameKingdom.keeper(id), str(ranks[id]))


static func rank_words(d: GameDynasty, id: String) -> String:
	return text("near_rank", {"town": town_name(d, id), "faction": GameFactions.name_of(GameKingdom.keeper(id)), "rank": GameKingdom.rank_name(str(data()["fealty"]["ranks"][id])).to_lower()})


static func swear(d: GameDynasty, id: String) -> Dictionary:
	var why := swear_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	_write(d, {"sworn": sworn(d) + [id], "near": (_of(d, "near") as Array).filter(func(e): return str(e["id"]) != id)})
	return GameKingdom._ok(d, text("swore_kingshold" if id == "kingshold" else "swore", {"town": town_name(d, id), "name": name_of(d)}))


static func _count_near(d: GameDynasty) -> void:
	var out: Array = []
	var oaths := sworn(d)
	for p in GameLeague.pacts(d):
		if str(p["kind"]) == "ally" and int(p["bond"]) >= _n("fealty", "bond") and str(p["id"]) not in oaths:
			out.append({"id": str(p["id"]), "n": mini(_n("fealty", "years"), near(d, str(p["id"])) + 1)})
	if out != _of(d, "near"):
		_write(d, {"near": out})


# ---------------------------------------------------------------- the trial of the realm

## The town held back: {town, name, since, tried}, {} for none.
static func back(d: GameDynasty) -> Dictionary:
	return _of(d, "back")


static func is_back(d: GameDynasty, id: String) -> bool:
	return d.kingdom.has("crown") and str(back(d).get("town", "")) == id and id != ""


## Whether the governor of a town could hold it back when an heir is chosen now.
static func _may_be_held(d: GameDynasty, id: String) -> bool:
	return id != capital(d) and back(d).is_empty() and GameKingdom.rules(d, id) and not GameWatch.threatened(d, id) \
		and GameKingdom.holdings(d).any(func(h): return str(h["id"]) != id and GameKingdom.rules(d, str(h["id"])))


## What the governors would do if candidate `i` were chosen: [{town, id, name, gen, how}], `how` one of heir (they are the one chosen), stays,
## leaves, back (at most one: the most aggrieved). Pure: the choosing screen tells it, `before_heir` does it. `bond` is what the player says
## of a twin (GameKin.note_siblings).
static func trial(d: GameDynasty, i: int, bond: bool = true) -> Array:
	var out: Array = []
	if not crowned(d) or d.state != "succession" or i < 0 or i >= d.candidates.size():
		return out
	var c: GameHeir = d.candidates[i]
	var worst := float(data()["trial"]["grudge"])
	var rebel := -1
	for g in governors(d):
		if governor(d, str(g["town"])).is_empty():
			continue
		var r: Dictionary = g.duplicate()
		r["how"] = "stays"
		if int(g["id"]) != 0:
			r["how"] = "leaves"
			for x in d.candidates:
				if x.id != int(g["id"]):
					continue
				if x == c:
					r["how"] = "heir"
				elif GameGrudges.is_child(x) and not GameKin.is_fostered(x):
					var way := GameKin.way(d, i, x, bond)
					if way in ["helper", "twin"] or way == "kept" and str(GameHeirship.pledge_of(d, x)["kind"]) != "town":
						r["how"] = "stays"
					elif way in ["against", ""] and _may_be_held(d, str(g["town"])):
						var grudge := GameHall.setting("grudge_max") if way == "against" else GameGrudges.grudge_for(x, GameHall.score(c))
						if grudge >= worst and (rebel < 0 or grudge > worst):
							worst = grudge
							rebel = out.size()
		out.append(r)
	if rebel >= 0:
		out[rebel]["how"] = "back"
	return out


## What the choosing screen says of candidate `i`: a line for each governor, whoever would hold a town back first. [] with no governors.
static func foretell(d: GameDynasty, i: int) -> Array:
	var out: Array = []
	for r in trial(d, i):
		var line := {"text": text("tell_" + str(r["how"]), {"name": r["name"], "town": town_name(d, str(r["town"])), "years": _num(_n("trial", "years"))}), "bad": r["how"] == "back"}
		if bool(line["bad"]):
			out.push_front(line)
		else:
			out.append(line)
	if not out.is_empty() and not bool(out[0]["bad"]):
		out.push_front({"text": text("tell_calm"), "bad": false})
	return out


## Candidate `i` is about to take over (GameDynasty.choose_heir, before anything has changed): the governors do what `foretell` said. Whoever
## stays is one of GameKin's from now on. Returns the lines told.
static func before_heir(d: GameDynasty, i: int) -> Array:
	var out: Array = []
	if not crowned(d) or i < 0 or i >= d.candidates.size():
		return out
	var c: GameHeir = d.candidates[i]
	var keep: Array = []
	var to := {}
	for r in trial(d, i):
		var how := str(r["how"])
		var vals := {"name": r["name"], "town": town_name(d, str(r["town"])), "heir": c.name, "years": _num(_n("trial", "years"))}
		if how == "stays" and int(r["id"]) != 0:
			var kin: Array = d.bloodline.get("kin", []).filter(func(k): return str(k["name"]) == str(r["name"]) and int(k["gen"]) == d.gen + 1 and str(k["role"]) != "wanderer")
			if kin.is_empty():   # (a twin who was sent away, or nobody noted who stands by the house)
				how = "leaves"
			else:
				r["id"] = 0
				r["gen"] = d.gen + 1
		if how == "stays":
			keep.append({"town": r["town"], "id": r["id"], "name": r["name"], "gen": r["gen"]})
		elif how == "back":
			to["back"] = {"town": r["town"], "name": r["name"], "since": GameKingdom._year(d), "tried": -1}
			GameKingdom.holding(d, str(r["town"]))["tax"] = "fair"
		if how != "heir":
			out.append(text(how, vals))
	var young: Array = []
	for x in d.candidates:
		if x != c and GameGrudges.is_child(x) and not GameFamilyDrama.is_grown(d, x) and young.size() < 8:
			young.append({"name": x.full_name(), "year": GameKingdom._year(d) + maxi(1, GameKingdom.ADULT - maxi(0, GameFamilyDrama.age_of(d, x)))})
	to["governors"] = keep
	to["young"] = young
	_write(d, to)
	return out


## A new heir has taken over (GameKingdom.on_succession): elders who have died leave their posts.
static func on_succession(d: GameDynasty, _c: GameHeir, msgs: Array) -> void:
	if crowned(d):
		_tidy(d, msgs)


## The years left to mend a town held back.
static func years_left(d: GameDynasty, y: int) -> int:
	return int(back(d).get("since", y)) + _n("trial", "years") - y


static func _back_error(d: GameDynasty) -> String:
	if back(d).is_empty() or GameKingdom._busy(d):
		return GameKingdom.text("busy")
	return GameKingdom.young_error(d)


static func back_vals(d: GameDynasty) -> Dictionary:
	var b := back(d)
	var h := GameKingdom.holding(d, str(b["town"]))
	return {"name": b["name"], "town": h["name"], "heir": d.heir.name, "gold": _num(pay_gold(d)), "n": _num(_n("trial", "fight_order")), "time": GameWatch.ride_words(d, h)}


## A visit: they listen in a calm town.
static func visit_error(d: GameDynasty) -> String:
	var why := _back_error(d)
	if why != "":
		return why
	var h := GameKingdom.holding(d, str(back(d)["town"]))
	return "" if int(h["order"]) >= _n("trial", "visit_order") else text("visit_calm", {"town": h["name"], "n": _num(int(h["order"])), "need": _num(_n("trial", "visit_order"))})


## The heir's ride there: whether the town is still to be won when they arrive.
static func _ride(d: GameDynasty) -> bool:
	var b := back(d)
	var years := GameWatch.ride(d, GameKingdom.holding(d, str(b["town"])))
	if years > 0.0:
		d.pass_time(years)
	return d.state == "life" and d.battle == null and str(back(d).get("town", "")) == str(b["town"])


## They kneel, and govern the town for the family: the grudge is let go, and they stand by the house (GameKin) from now on.
static func visit(d: GameDynasty) -> Dictionary:
	var why := visit_error(d)
	if why != "":
		return GameKingdom._no(why)
	if not _ride(d):
		return GameKingdom._no(text("late", {"heir": d.heir.name}))
	var b := back(d)
	var vals := back_vals(d)
	var gen := _peace(d, str(b["name"]))
	_write(d, {"back": {}})
	var key := "visited_home"   # (peace was made with them before, or no crown is worn: the town comes home and nobody governs it)
	if gen > 0 and crowned(d):
		var row := {"town": str(b["town"]), "id": 0, "name": str(b["name"]), "gen": gen}
		if relatives(d).any(func(r): return r["key"] == _key(row)):
			_write(d, {"governors": governors(d) + [row]})
			key = "visited"
	return GameKingdom._ok(d, text(key, vals))


## The grudge of `name` is over and they stand by the house: the generation they are of, 0 when nobody remembers one.
static func _peace(d: GameDynasty, name: String) -> int:
	for r in d.rivals:
		if str(r["name"]) == name:
			var gen := int(r["gen"])
			GameKin.stand_by(d, r)
			return gen
	return 0


static func pay_gold(d: GameDynasty) -> int:
	return GameKingdom._gold(d, float(data()["trial"]["gold"]))


static func pay_error(d: GameDynasty) -> String:
	var why := _back_error(d)
	return why if why != "" else ("" if d.heir.gold >= pay_gold(d) else text("gold_short", {"gold": _num(pay_gold(d))}))


static func pay(d: GameDynasty) -> Dictionary:
	var why := pay_error(d)
	if why != "":
		return GameKingdom._no(why)
	var vals := back_vals(d)
	d.heir.gold -= pay_gold(d)
	GameKin._drop_rival(d, str(back(d)["name"]))
	_write(d, {"back": {}})
	return GameKingdom._ok(d, text("paid", vals))


static func fight_error(d: GameDynasty) -> String:
	var why := _back_error(d)
	return why if why != "" else (text("tried", {"heir": d.heir.name}) if int(back(d)["tried"]) == GameKingdom._year(d) else "")


static func fight(d: GameDynasty) -> Dictionary:
	var why := fight_error(d)
	if why != "":
		return GameKingdom._no(why)
	var line := text("fighting", back_vals(d))
	d._say(line)
	if not _ride(d):
		return GameKingdom._no(text("late", {"heir": d.heir.name}))
	var b := back(d).duplicate()
	b["tried"] = GameKingdom._year(d)
	_write(d, {"back": b})
	if not GameWatch._fight(d, GameKingdom.holding(d, str(b["town"])), GameWatch.band(d, "bandits", _n("trial", "foes")), float(data()["trial"]["level_mult"]), "back"):
		return GameKingdom._no(GameKingdom.text("busy"))
	return {"ok": true, "message": line}


## A fight for a town held back is over (GameKingdom.after_fight, which has let the note of it go).
static func after_fight(d: GameDynasty, f: Dictionary, result: String, msgs: Array) -> void:
	if not is_back(d, str(f["id"])):
		return
	var h := GameKingdom.holding(d, str(f["id"]))
	var line := text("won_not", {"heir": d.heir.name, "town": h["name"]})
	if result == "victory":
		_write(d, {"back": {}})
		h["order"] = clampi(int(h["order"]) + _n("trial", "fight_order"), GameKingdom._n("order", "low"), 100)
		line = text("won", {"heir": d.heir.name, "town": h["name"]})
	msgs.append(line)
	d._say(line)


## A host was beaten with the heir at the head (GameWatch): one of the deeds a crown may stand on.
static func note_led(d: GameDynasty) -> void:
	if laws(d) and int(_of(d, "led")) == 0:
		_write(d, {"led": 1})


# ---------------------------------------------------------------- the years

## The realm's year (GameKingdom.on_years): the posts, the oaths, the town held back, and whether the realm is still one. No year of an heir who
## is not grown counts against the house.
static func on_realm_year(d: GameDynasty, y: int, _first: int, told: Array) -> void:
	if not d.kingdom.has("crown"):
		return
	var grown := d.heir.age - (d.world.year - float(y)) >= float(GameKingdom.ADULT)
	if not back(d).is_empty() and str((d.kingdom.get("fight", {}) as Dictionary).get("for", "")) != "back":
		_back_year(d, y, grown, told)
	if not crowned(d):
		return
	_tidy(d, told)
	if not (_of(d, "young") as Array).is_empty() and (_of(d, "young") as Array).all(func(c): return y >= int(c["year"])):
		_write(d, {"young": []})
	var oaths := sworn(d)
	for id in _of(d, "sworn"):
		if id not in oaths:
			told.append(text("unsworn", {"town": town_name(d, str(id))}))
	if oaths.size() != (_of(d, "sworn") as Array).size():
		_write(d, {"sworn": oaths})
	_count_near(d)
	if GameKingdom.holdings(d).size() >= _n("few", "towns"):
		if int(_of(d, "few")) > 0:
			_write(d, {"few": 0})
	elif grown:
		var n := int(_of(d, "few")) + 1
		var left := _n("few", "years") - n
		var vals := {"name": name_of(d), "towns": _num(_n("few", "towns")), "n": _num(left), "house": d.dynasty_name}
		if left <= 0:
			_lay(d)
			told.append(text("few_laid", vals))
		else:
			_write(d, {"few": n})
			told.append(text("few_one" if left == 1 else "few", vals))


static func _back_year(d: GameDynasty, y: int, grown: bool, told: Array) -> void:
	var b := back(d)
	if y <= int(b["since"]):
		return
	if not grown:
		var later := b.duplicate()
		later["since"] = int(b["since"]) + 1
		_write(d, {"back": later})
		return
	var left := years_left(d, y)
	var vals := {"name": b["name"], "town": town_name(d, str(b["town"])), "n": _num(left), "house": d.dynasty_name}
	if left > 0:
		told.append(text("back_year_one" if left == 1 else "back_year", vals))
		return
	GameKingdom._leave(d, str(b["town"]))
	told.append(text("back_gone", vals))


## A town leaves the house (GameKingdom._leave): its governor's post with it, and a new capital if it was that. With no town left there is no realm.
static func on_leave(d: GameDynasty, id: String) -> void:
	if not d.kingdom.has("crown"):
		return
	if is_back(d, id):
		_write(d, {"back": {}})
	if not crowned(d):
		return
	if GameKingdom.holdings(d).is_empty():
		_lay(d)
		return
	_write(d, {"governors": governors(d).filter(func(g): return str(g["town"]) != id)})
	if capital(d) == id:
		var to := capitals(d) if not capitals(d).is_empty() else GameKingdom.holdings(d)
		_write(d, {"capital": str(to[0]["id"])})
		d._say(text("capital_new", {"name": name_of(d), "capital": to[0]["name"]}))


# ---------------------------------------------------------------- what is seen of it

## The realm on the world map: [{id, x, z, sworn}] for each town of a crowned house and each sworn to it. [] with no crown.
static func realm(d: GameDynasty) -> Array:
	var out: Array = []
	if not d.kingdom.has("crown") or not crowned(d):
		return out
	for h in GameKingdom.holdings(d):
		if not is_back(d, str(h["id"])):
			out.append({"id": str(h["id"]), "x": int(h["x"]), "z": int(h["z"]), "sworn": false})
	for id in sworn(d):
		var p := GameLeague.pact(d, str(id))
		out.append({"id": str(id), "x": int(p["x"]), "z": int(p["z"]), "sworn": true})
	return out


## The line the world map's card adds for a town, "" for none.
static func map_note(d: GameDynasty, id: String) -> String:
	if not d.kingdom.has("crown"):
		return ""
	if is_back(d, id):
		return text("map_back", {"who": back(d)["name"], "n": _num(years_left(d, GameKingdom._year(d)))})
	if not crowned(d):
		return ""
	if capital(d) == id:
		return text("map_capital", {"name": name_of(d)})
	return text("map_sworn", {"name": name_of(d)}) if id in sworn(d) else ""


# ---------------------------------------------------------------- loading and checks

## The saved crown made safe against the towns and pacts that were kept: a capital not held gives way to the first town, a law nobody knows to
## the first, a sworn town must be an ally and so none of the house's, one town and one relative to a post. Whether a governor still lives is
## asked once the family is there (`settle`).
static func load_crown(v: Variant, held: Array, pacts: Array) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var got := BLANK.duplicate(true)
	var ids := held.map(func(h): return str(h["id"]))
	var allies := pacts.filter(func(p): return p["kind"] == "ally").map(func(p): return str(p["id"]))
	var name := GameSettle.clean_name(GameLoad.text(v.get("name")))
	if name != "" and not held.is_empty():
		got["name"] = name
		got["capital"] = GameLoad.text(v.get("capital")) if GameLoad.text(v.get("capital")) in ids else ids[0]
		got["law"] = GameLoad.text(v.get("law")) if not law_def(GameLoad.text(v.get("law"))).is_empty() else str(data()["laws"][0]["id"])
		got["since"] = GameLoad.whole(v.get("since"), 0, 0)
		got["law_gen"] = GameLoad.whole(v.get("law_gen"), 1, 1)
		got["few"] = GameLoad.whole(v.get("few"), 0, 0, _n("few", "years") - 1)
		var keys: Array = []
		for g in GameLoad.dicts(v.get("governors")):
			var row := {"town": GameLoad.text(g.get("town")), "id": GameLoad.whole(g.get("id"), -1, -1), "name": _load_name(g.get("name")), "gen": GameLoad.whole(g.get("gen"), 0, 0)}
			if row["town"] not in ids or row["id"] < 0 or row["name"] == "" or _key(row) in keys or got["governors"].any(func(x): return x["town"] == row["town"]):
				continue
			keys.append(_key(row))
			got["governors"].append(row)
		for id in GameLoad.arr(v.get("sworn")):
			if GameLoad.text(id) in allies and GameLoad.text(id) not in got["sworn"] and got["sworn"].size() < _n("fealty", "max"):
				got["sworn"].append(GameLoad.text(id))
		for e in GameLoad.dicts(v.get("near")):
			var id := GameLoad.text(e.get("id"))
			var n := GameLoad.whole(e.get("n"), 0, 0, _n("fealty", "years"))
			if id in allies and n > 0 and id not in got["sworn"] and not got["near"].any(func(x): return x["id"] == id):
				got["near"].append({"id": id, "n": n})
		for e in GameLoad.dicts(v.get("young")):
			if _load_name(e.get("name")) != "" and got["young"].size() < 8:
				got["young"].append({"name": _load_name(e.get("name")), "year": GameLoad.whole(e.get("year"), 0, 0)})
	var b := GameLoad.dict(v.get("back"))
	var town := GameLoad.text(b.get("town"))
	if town in ids and town != got["capital"] and held.size() > 1 and not held.any(func(h): return h["id"] == town and GameWatch.occupied(h)):
		got["back"] = {"town": town, "name": _load_name(b.get("name")), "since": GameLoad.whole(b.get("since"), 0, 0), "tried": GameLoad.whole(b.get("tried"), -1, -1)}
		got["governors"] = got["governors"].filter(func(g): return g["town"] != town)
	got["led"] = GameLoad.whole(v.get("led"), 0, 0, 1)
	got["raised"] = maxi(GameLoad.whole(v.get("raised"), 0, 0), 1 if got["name"] != "" else 0)
	for k in BLANK:
		if got[k] != BLANK[k]:
			out[k] = got[k]
	return out


static func _load_name(v: Variant) -> String:
	return GameSettle.clean_name(GameLoad.text(v))


static func load_fight(v: Dictionary, crown: Dictionary) -> Dictionary:
	var id := GameLoad.text(v.get("id"))
	return {"id": id, "for": "back"} if GameLoad.text(v.get("for")) == "back" and str((crown.get("back", {}) as Dictionary).get("town", "")) == id and id != "" else {}


## What only the whole save can say (GameDynasty.from_dict): years a damaged save puts in the future come back to `now`, a house on older laws
## has no crown, and governors who are no longer of the family lose their posts.
static func settle(d: GameDynasty, now: int) -> void:
	if not d.kingdom.has("crown"):
		return
	if not laws(d):
		GameKingdom._put(d, "crown", {})
		return
	var to := {"since": mini(int(_of(d, "since")), now), "law_gen": mini(int(_of(d, "law_gen")), d.gen), "raised": mini(int(_of(d, "raised")), d.gen)}
	if not back(d).is_empty():
		var b := back(d).duplicate()
		b["since"] = mini(int(b["since"]), now)
		b["tried"] = mini(int(b["tried"]), now)
		to["back"] = b
	to["young"] = (_of(d, "young") as Array).map(func(c): return {"name": c["name"], "year": mini(int(c["year"]), now + GameKingdom.ADULT)})
	_write(d, to)
	if d.state == "life":
		_tidy(d, [])


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["raise", "few", "laws", "governor", "fealty", "trial", "tint", "throne", "text"]:
		if not d.has(k):
			out.append("crown.json has no %s" % k)
	if not out.is_empty():
		return out
	var r: Dictionary = d["raise"]
	if int(r["towns"]) < int(d["few"]["towns"]) or int(r["towns"]) > GameKingdom._n("limits", "holdings") or int(r["allies"]) < 1 or int(r["gold"]) < 1:
		out.append("crown.json: raising needs gold, an ally, and at least few.towns towns")
	if float(r["echo"]) < 0.0 or float(r["echo"]) > 0.2:
		out.append("crown.json: raise.echo must be at most 0.2")
	if int(d["few"]["years"]) < 2 or int(d["trial"]["years"]) < 2:
		out.append("crown.json: a crown or a town is lost over years, with a warning (few.years, trial.years 2 or more)")
	var ids: Array = []
	for l in d["laws"]:
		var id := str(l.get("id", ""))
		if id == "" or id in ids or str(l.get("name", "")) == "" or str(l.get("about", "")) == "":
			out.append("crown.json: law '%s' needs an id of its own, a name and a text" % id)
		ids.append(id)
		for k in l:
			if str(k) not in ["id", "name", "about", "settlers", "dues", "wages", "works", "rest", "share"]:
				out.append("crown.json: law '%s' has '%s', which no law does" % [id, k])
		if float(l.get("dues", 1.0)) > 1.0 or float(l.get("dues", 1.0)) < 0.5 or float(l.get("wages", 1.0)) > 1.0 or float(l.get("wages", 1.0)) < 0.5:
			out.append("crown.json: law '%s': dues and wages must be 0.5 to 1" % id)
		if int(l.get("works", 0)) < 0 or int(l.get("settlers", 0)) < 0 or int(l.get("settlers", 0)) > 20 or int(l.get("rest", 0)) < 0 or int(l.get("rest", 0)) > 20:
			out.append("crown.json: law '%s': works must not be below 0, settlers and rest 0 to 20" % id)
		if l.has("share") and not GameKingdom.data()["shares"].any(func(s): return int(s) == int(l["share"])):
			out.append("crown.json: law '%s': share must be one of kingdom.json's" % id)
	if ids.is_empty():
		out.append("crown.json: a crown needs a law")
	var f: Dictionary = d["fealty"]
	if int(f["bond"]) < int(GameLeague.data()["ally"]["at"]) or int(f["bond"]) > 100 or int(f["years"]) < 1 or int(f["max"]) < 1 or int(f["max"]) > int(GameLeague.data()["limits"]["pacts"]):
		out.append("crown.json: fealty needs a bond an ally can reach, years, and no more oaths than pacts")
	for id in f["ranks"]:
		if GameKingdom.keeper(str(id)) == "" or GameKingdom.rank_name(str(f["ranks"][id])) == str(f["ranks"][id]):
			out.append("crown.json: fealty.ranks '%s' needs a town with a keeper and a rank" % id)
	var t: Dictionary = d["trial"]
	if int(t["gold"]) < 1 or int(t["foes"]) < 1 or int(t["visit_order"]) > GameKingdom._n("order", "rest"):
		out.append("crown.json: a town held back must be mendable: gold, foes, and an order it reaches by itself (trial)")
	if float(t["grudge"]) <= 0.0 or float(t["grudge"]) > GameHall.setting("grudge_max"):
		out.append("crown.json: trial.grudge must be above 0 and at most the highest grudge")
	for k in ["sky", "sky_low", "ground", "accent"]:
		if typeof(d["throne"].get(k)) != TYPE_ARRAY or d["throne"][k].size() != 3:
			out.append("crown.json: throne.%s is no colour" % k)
	return out
